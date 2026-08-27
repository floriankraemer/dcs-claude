# DCS Singletons

Single-instance tables exported into the Mission Scripting Environment.

## env — simulator log

```lua
env.info(message, showMessageBox)     -- log with "INFO"
env.warning(message, showMessageBox)  -- "WARNING"
env.error(message, showMessageBox)    -- "ERROR"
env.setErrorMessageBoxEnabled(on)     -- popup on every Lua error
```

`showMessageBox` is optional; in multiplayer/servers never enable it. Log lands in `Saved Games/DCS/Logs/dcs.log`.

## timer

```lua
Time timer.getTime()      -- model time, seconds
Time timer.getAbsTime()   -- mission time (model time + mission start)
Time timer.getTime0()     -- mission start time

FunctionId timer.scheduleFunction(FunctionToCall f, any arg, Time time)
timer.setFunctionTime(FunctionId id, Time time)
timer.removeFunction(FunctionId id)
```

`FunctionToCall(arg, time)` must return the model time of the next call, or `nil` to stop.

## land — terrain

```lua
land.SurfaceType = { LAND, SHALLOW_WATER, WATER, ROAD, RUNWAY }

boolean land.isVisible(Vec3 from, Vec3 to)   -- terrain LOS only; ignores units/objects
Distance land.getHeight(Vec2 point)          -- altitude MSL
Vec3 land.getIP(Vec3 from, Vec3 direction, Distance maxDistance)  -- ray/terrain hit, nil if none
array of Vec3 land.profile(Vec3 from, Vec3 to)  -- terrain profile; first = from, last = to
enum land.SurfaceType land.getSurfaceType(Vec2 point)
```

`land.getIP` `direction` must be normalised.

## atmosphere

```lua
Vec3 atmosphere.getWind(Vec3 point)               -- no turbulence
Vec3 atmosphere.getWindWithTurbulence(Vec3 point)
```

## world

### Events

```lua
world.event = {
  S_EVENT_SHOT, S_EVENT_HIT, S_EVENT_TAKEOFF, S_EVENT_LAND, S_EVENT_CRASH,
  S_EVENT_EJECTION, S_EVENT_REFUELING, S_EVENT_DEAD, S_EVENT_PILOT_DEAD,
  S_EVENT_BASE_CAPTURED,
  S_EVENT_MISSION_START,   -- cannot be caught in script: fires before script load
  S_EVENT_MISSION_END, S_EVENT_TOOK_CONTROL, S_EVENT_REFUELING_STOP,
  S_EVENT_BIRTH, S_EVENT_HUMAN_FAILURE, S_EVENT_ENGINE_STARTUP,
  S_EVENT_ENGINE_SHUTDOWN, S_EVENT_PLAYER_ENTER_UNIT, S_EVENT_PLAYER_LEAVE_UNIT,
  S_EVENT_PLAYER_COMMENT, S_EVENT_SHOOTING_START, S_EVENT_SHOOTING_END,
  S_EVENT_MARK_ADDED, S_EVENT_MARK_CHANGE, S_EVENT_MARK_REMOVED,
  S_EVENT_KILL, S_EVENT_SCORE, S_EVENT_UNIT_LOST,
  S_EVENT_LANDING_AFTER_EJECTION, S_EVENT_PARATROOPER_LENDING,
  S_EVENT_DISCARD_CHAIR_AFTER_EJECTION, S_EVENT_WEAPON_ADD,
  S_EVENT_TRIGGER_ZONE, S_EVENT_LANDING_QUALITY_MARK, S_EVENT_BDA,
  S_EVENT_AI_ABORT_MISSION, S_EVENT_DAYNIGHT, S_EVENT_FLIGHT_TIME,
  S_EVENT_PLAYER_SELF_KILL_PILOT, S_EVENT_PLAYER_CAPTURE_AIRFIELD,
  S_EVENT_EMERGENCY_LANDING,  -- bot ditches; "group dead" can't be met
}

world.BirthPlace = {
  wsBirthPlace_Air, wsBirthPlace_RunWay, wsBirthPlace_Park,
  wsBirthPlace_Heliport_Hot, wsBirthPlace_Heliport_Cold,
}

Event = {
  id = enum world.event,
  time = Time,
  initiator = Unit,
  target = Unit,
  place = Unit,
  subPlace = enum world.BirthPlace,
  weapon = Weapon,
}

world.addEventHandler(handler)     -- handler:onEvent(event)
world.removeEventHandler(handler)
```

Not all fields are valid for any given event. `S_EVENT_EMERGENCY_LANDING` is the reliable way to detect a ditched bot.

### Lookups

```lua
Unit world.getPlayer()
array of Airbase world.getAirbases()
```

### Volume search

```lua
world.VolumeType = { SEGMENT, BOX, SPHERE, PYRAMID }

VolumeSegment = { id = world.VolumeType.SEGMENT, params = { from = Vec3, to = Vec3 } }
VolumeBox     = { id = world.VolumeType.BOX,     params = { min = Vec3, max = Vec3 } }
VolumeSphere  = { id = world.VolumeType.SPHERE,  params = { point = Vec3, radius = Distance } }
VolumePyramid = { id = world.VolumeType.PYRAMID, params = { pos = Position3, length = Distance,
                                                            halfAngleHor = Angle, halfAngleVer = Angle } }

world.searchObjects(objectCategory, volume, handler, data)
-- handler(object, data) -> return true to continue search, false to stop
```

`objectCategory` is one `Object.Category` or an array of them. Box `min` = western-southern-lower, `max` = eastern-northern-upper.

### Persistence (miz/sav)

```lua
world.getPersistenceData(name)              -- Lua value or nil
world.setPersistenceHandler(name, handler)  -- handler() -> JSON-serialisable Lua value
world.setPersistencePassthrough({'data1','data2'})
```

- `name` may only contain `[a-zA-Z0-9_ -]`.
- `getPersistenceData` is for the **init part** of a script. During the mission it always returns what was in the original miz/sav; the store updates only when the simulation finishes.
- The save handler is called every time the state is saved; saving mid-mission does not change what `getPersistenceData` returns (deliberate — state saving must not influence the sim).
- Stored as `persistence/<name>.json` inside the .miz/.sav.
- Names are a shared namespace across scripts and frameworks — that is intentional; pick a distinctive prefix.
- Passthrough only applies to missions loaded via the `LOAD MISSION` trigger action; any other load path clears the list.

### Weather / fog

```lua
world.weather.getFogThickness()            -- metres, 0 if no fog
world.weather.setFogThickness(thickness)   -- limits [100; 5000]; 0 disables; clamped to cloud base
world.weather.getFogVisibilityDistance()   -- metres, 0 if no fog
world.weather.setFogVisibilityDistance(v)  -- limits [100; 100000]; 0 disables
world.weather.setFogAnimation({ {5, 1000, 500}, {50, 2000, 400} })  -- {relTime s, visibility m, thickness m}
world.weather.setFogAnimation()            -- discard current animation
```

Animation times are relative to now and must increase. First key at `time = 0` applies immediately; otherwise the animation starts from the current fog state. Any set* call discards the running animation.

## coalition

```lua
coalition.side    = { NEUTRAL, RED, BLUE }
coalition.service = { ATC, AWACS, TANKER, FAC }

enum coalition.side coalition.getCountryCoalition(enum country.id country)
Vec3 coalition.getMainRefPoint(enum coalition.side coalition)   -- bullseye

RefPoint = { callsign = number, type = number, point = Vec3 }
array of RefPoint coalition.getRefPoints(side)
coalition.addRefPoint(side, RefPoint)

array of Unit        coalition.getServiceProviders(side, enum coalition.service serviceId)
array of Unit        coalition.getPlayers(side)          -- local and remote
array of Airbase     coalition.getAirbases(side)
array of Group       coalition.getGroups(side, groupCategory or nil)
array of StaticObject coalition.getStaticObjects(side)

Group  coalition.addGroup(enum country.id country, enum Group.Category cat, table groupData)
Static coalition.addStaticObject(enum country.id country, table staticObjectData)
```

`groupData` / `staticObjectData` use the same format as the mission file. Rules:

- Coalition is derived from the country.
- A name collision destroys the existing group/unit and the new one inherits its mission ID.
- Spawning a group containing a player aircraft destroys the unit the player currently controls.
- Groups with **client** aircraft are not allowed.
- Missing or busy group mission ID → assigned automatically. Missing/busy unit mission ID → set to the unit name.

## country

```lua
country.id = {
  RUSSIA, UKRAINE, USA, TURKEY, UK, FRANCE, GERMANY, CANADA, SPAIN,
  THE_NETHERLANDS, BELGIUM, NORWAY, DENMARK, ISRAEL, GEORGIA,
  INSURGENTS, ABKHAZIA, SOUTH_OSETIA, ITALY,
}
```

(The live table has grown well past this documented list; enumerate `country.id` at runtime rather than hardcoding.)

## trigger

```lua
trigger.smokeColor = { Green, Red, White, Orange, Blue }
trigger.flareColor = { Green, Red, White, Yellow }
```

### trigger.misc

```lua
number      trigger.misc.getUserFlag(string userFlagName)
TriggerZone trigger.misc.getZone(string triggerZoneName)   -- { point = Vec3, radius = Distance }
```

### trigger.action

```lua
trigger.action.setUserFlag(name, value)          -- number or boolean (0/1)
trigger.action.userEvent(...)                    -- fires onGameEvent('user_event', ...) hooks; 0-N booleans/numbers/strings

trigger.action.outSound(soundFile)               -- file must be inside the .miz
trigger.action.outSoundForCoalition(side, soundFile)
trigger.action.outSoundForCountry(countryId, soundFile)
trigger.action.outSoundForGroup(groupId, soundFile)

trigger.action.outText(text, delay)
trigger.action.outTextForCoalition(side, text, delay)
trigger.action.outTextForCountry(countryId, text, delay)
trigger.action.outTextForGroup(groupId, text, delay)

trigger.action.explosion(Vec3 point, number power)
trigger.action.smoke(Vec3 point, enum trigger.smokeColor color)
trigger.action.illuminationBomb(Vec3 point)
trigger.action.signalFlare(Vec3 point, enum trigger.flareColor color, Azimuth azimuth)

trigger.action.radioTransmission(fileName, Vec3 point, enum radio.modulation modulation,
                                 boolean loop, number frequencyHz, number powerWatts)

-- F10 Other menu; each sets userFlagName to userFlagValue (default 1).
-- These wrap the corresponding missionCommands.* calls.
trigger.action.addOtherCommand(name, userFlagName, userFlagValue)
trigger.action.removeOtherCommand(name)
trigger.action.addOtherCommandForCoalition(side, name, userFlagName, userFlagValue)
trigger.action.removeOtherCommandForCoalition(side, name)
trigger.action.addOtherCommandForGroup(groupId, name, userFlagName, userFlagValue)
trigger.action.removeOtherCommandForGroup(groupId, name)

trigger.action.setAITask(Group group, number taskIndex)   -- set triggered task
trigger.action.pushAITask(Group group, number taskIndex)
trigger.action.activateGroup(Group group)     -- group:activate()
trigger.action.deactivateGroup(Group group)   -- group:destroy()
trigger.action.setGroupAIOn(Group group)      -- controller:setOnOff(true)
trigger.action.setGroupAIOff(Group group)     -- controller:setOnOff(false)
trigger.action.groupStopMoving(Group group)      -- StopRoute command, value = true
trigger.action.groupContinueMoving(Group group)  -- StopRoute command, value = false
```

## coord

```lua
Vec3 coord.LLtoLO(GeoCoord lat, GeoCoord lon, Distance alt)   -- alt optional, default 0
GeoCoord, GeoCoord, Distance coord.LOtoLL(Vec3 point)         -- alt = point.y
MGRS coord.LLtoMGRS(GeoCoord lat, GeoCoord lon)
GeoCoord, GeoCoord coord.MGRStoLL(MGRS mgrs)
```

`MGRS = { UTMZone = string, MGRSDigraph = string, Easting = number, Northing = number }`. Digit count sets precision: 0→100 km, 1→10 km, 2→1 km, 3→100 m, 4→10 m. Latitude positive = north, longitude positive = east.

## radio

```lua
radio.modulation = { AM, FM }
```

## missionCommands — F10 Other menu

```lua
Path missionCommands.addCommand(name, path_or_nil, commandFunction, argument)
Path missionCommands.addSubMenu(name, path_or_nil)
Path missionCommands.removeItem(path_or_nil)      -- nil clears the root menu

Path missionCommands.addCommandForCoalition(side, name, path_or_nil, fn, arg)
Path missionCommands.addSubMenuForCoalition(side, name, path_or_nil)
Path missionCommands.removeItemForCoalition(side, path_or_nil)

Path missionCommands.addCommandForGroup(groupId, name, path_or_nil, fn, arg)
Path missionCommands.addSubMenuForGroup(groupId, name, path_or_nil)
Path missionCommands.removeItemForGroup(groupId, path_or_nil)
```

`Path` is an internal type — never construct one, only pass back what `addCommand*`/`addSubMenu*` returned. Group variants work for airborne, ground and naval groups.

## AI — constants used by Controller

```lua
AI.Skill = { AVERAGE, GOOD, HIGH, EXCELLENT, PLAYER, CLIENT }

AI.Task.WeaponExpend      = { ONE, TWO, FOUR, QUARTER, HALF, ALL }
AI.Task.OrbitPattern      = { CIRCLE, RACE_TRACK }
AI.Task.Designation       = { NO, AUTO, WP, IR_POINTER, LASER }
AI.Task.WaypointType      = { TAKEOFF, TAKEOFF_PARKING, TURNING_POINT, LAND }
AI.Task.TurnMethod        = { FLY_OVER_POINT, FIN_POINT }
AI.Task.AltitudeType      = { BARO, RADIO }
AI.Task.VehicleFormation  = { OFF_ROAD, ON_ROAD, RANK, CONE, DIAMOND, VEE,
                              ECHELON_LEFT, ECHELON_RIGHT }

AI.Option = { Air = { id = ..., val = ... },
              Ground = { id = ..., val = ... },
              Naval = { id = ..., val = ... } }
```

`AI.Option.<domain>.val` is keyed by option-identifier name. Full option matrix: ai-tasking.md.

## Types recap

| Type | Meaning |
|---|---|
| `Time` | seconds |
| `Distance` | metres |
| `Angle` / `Azimuth` | radians; azimuth = rotation about world y, counter-clockwise |
| `Mass` | kilograms |
| `TypeName` | e.g. `"Su-27"`, `"KAMAZ"`, `"M2 Bradley"` |
| `AttributeName` | from `./Scripts/Database/db_attributes.lua`; per-type attributes under `planes/`, `helicopters/`, `vehicles/`, `navy/` |
| `Desc` | `{ typeName, displayName, attributes }` — base of every descriptor |
| `Box3` | `{ min = Vec3, max = Vec3 }` |
