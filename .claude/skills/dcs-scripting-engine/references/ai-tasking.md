# DCS Controller — Tasks, Commands, Behaviour Options

A `Controller` is one instance of AI. It holds the current **main task**, active **enroute tasks** and **behaviour options**, and executes **commands**.

Aircraft have a per-unit controller *and* a group controller. Ground and naval units have **only** a group controller — `Unit.getController()` returns nil, so tasks always apply to the whole group.

```lua
ctl:setOnOff(boolean)   -- enable/disable controller. Ground / naval groups ONLY.

ctl:setTask(Task)       -- reset current task, then set this one
ctl:resetTask()
ctl:pushTask(Task)      -- push to front of queue and activate; setTask later clears the queue
ctl:popTask()           -- pop front, activate next; acts like resetTask when queue empties
boolean ctl:hasTask()

ctl:setCommand(Command)
ctl:setOption(OptionId, OptionValue)
```

Every task and command is `{ id = string, params = { ... } }`.

---

## Main tasks — airborne units/groups

### NoTask
```lua
{ id = 'NoTask', params = {} }
```
Empty task; finishes as soon as it starts.

### AttackGroup
```lua
{ id = 'AttackGroup', params = {
    groupId = Group.ID,
    weaponType = number,            -- optional bitmask from Weapon.flag; unset = no limit
    expend = enum AI.Task.WeaponExpend,  -- optional; unset = AI decides
    attackQty = number,             -- optional; max number of attacks
    directionEnabled = boolean,
    direction = Azimuth,            -- desired ingress direction target→attacker
    altitudeEnabled = boolean,
    altitude = Distance,            -- desired attack start altitude
    attackQtyLimit = boolean,
} }
```

`attackQtyLimit` selects how `attackQty` is read: `true` → hard limit (AttackGroup / AttackUnit); `false` → desired pass count (Bombing / BombingRunway). If terrain blocks the requested ingress direction or altitude, the AI picks the nearest workable one. Setting an explicit altitude means the aircraft will *not* attack from safe altitude.

### AttackUnit
```lua
{ id = 'AttackUnit', params = {
    unitId = Unit.ID, weaponType, expend, attackQty, direction,
    attackQtyLimit = boolean,
    groupAttack = boolean,   -- optional; every aircraft of the group engages. Group-assigned tasks only.
} }
```

### Bombing
```lua
{ id = 'Bombing', params = {
    point = Vec2,            -- ground point to deliver on
    weaponType, expend,
    attackQty = number,      -- desired number of passes (different meaning than AttackGroup)
    direction = Azimuth, groupAttack = boolean,
} }
```

### AttackMapObject
```lua
{ id = 'AttackMapObject', params = { point = Vec2, weaponType, expend, attackQty,
                                     direction, groupAttack } }
```
`point` must be within 2000 m of the map object. Map objects have no ID the Mission Editor can reference, hence the coordinate.

### BombingRunway
```lua
{ id = 'BombingRunway', params = { runwayId = AirdromeId, weaponType, expend, attackQty,
                                   direction, groupAttack } }
```
`attackQty` = desired number of attacks.

### Orbit
```lua
{ id = 'Orbit', params = {
    pattern = enum AI.Task.OrbitPattern,  -- "Circle" | "Race-Track"
    point = Vec2,      -- optional; defaults to current waypoint
    point2 = Vec2,     -- optional; second point of the race-track right leg, defaults to next waypoint
    speed = Distance,  -- optional; defaults to 1.5 × stall speed
    altitude = Distance, -- optional; defaults to current waypoint altitude
} }
```
Circle turns left around `point`. Race-track = two parallel legs with 180° left turns; `point`→`point2` is the right leg.

### Refueling
```lua
{ id = 'Refueling', params = {} }
```
Refuels from the nearest tanker.

### Land — helicopters only
```lua
{ id = 'Land', params = { point = Vec2, durationFlag = boolean, duration = Time } }
```

### Follow
```lua
{ id = 'Follow', params = {
    groupId = Group.ID,
    pos = Vec3,                -- offset relative to the lead of the followed group, in that lead's frame
    lastWptIndexFlag = boolean,
    lastWptIndex = number,     -- detach when the followed group passes this waypoint
} }
```
If the followed group is on the ground, the follower orbits instead.

### Escort
```lua
{ id = 'Escort', params = {
    groupId, pos, lastWptIndexFlag, lastWptIndex,
    engagementDistMax = Distance,     -- disengages beyond 1.5 × this
    targetTypes = array of AttributeName,
} }
```

### Mission — fly a route
```lua
{ id = 'Mission', params = { route = { points = {
    [1] = {
      type = enum AI.Task.WaypointType,   -- TAKEOFF / TAKEOFF_PARKING / TURNING_POINT / LAND
      airdromeId = Airbase.ID,            -- LAND waypoints only
      helipadId = Airbase.ID,             -- LAND on helipad/ship
      action = enum AI.Task.TurnMethod,   -- FLY_OVER_POINT / FIN_POINT
      x = Distance, y = Distance,         -- 2D coords (x = north, y = east)
      alt = Distance,
      alt_type = enum AI.Task.AltitudeType,  -- BARO / RADIO
      speed = Distance,                   -- TAS; only if speed_locked
      speed_locked = boolean,
      ETA = Time,                         -- time-on-target; only if ETA_locked
      ETA_locked = boolean,
      name = string,                      -- ME helper only, no sim effect
      task = Task,                        -- performed on passing the waypoint (usually a ComboTask)
    },
    [2] = { ... },
} } } }
```

## Main tasks — ground units

### FireAtPoint
```lua
{ id = 'FireAtPoint', params = { point = Vec2, radius = Distance } }
```
Fires until out of ammo. With `radius`, shots scatter inside the zone; without it, all fire at the exact point.

### Hold
```lua
{ id = 'Hold', params = {} }
```

### Mission (ground route)
```lua
{ id = 'Mission', params = { route = { points = {
    [1] = { action = enum AI.Task.VehicleFormation,  -- OFF_ROAD / ON_ROAD / RANK / CONE / ...
            x, y, speed, ETA, ETA_locked, name, task },
} } } }
```
`ETA_locked = true` makes ETA a required arrival time (group adjusts speed); false makes it an ME-only estimate.

## Main tasks — airborne and ground

### FAC_AttackGroup
```lua
{ id = 'FAC_AttackGroup', params = {
    groupId = Group.ID,
    weaponType = number,                    -- optional Weapon.flag bitmask
    designation = enum AI.Task.Designation,  -- optional
    datalink = boolean,                      -- optional, default enabled
} }
```
Makes the unit (or the group lead) a FAC controlling destruction of an enemy ground group; the shooter is a player-controlled allied CAS aircraft in contact with the FAC.

---

## Enroute tasks

All enroute tasks carry `priority` (lower number = higher priority). They permit engagement alongside the main task rather than replacing it.

### Airborne

```lua
{ id = 'EngageTargets', params = { maxDist = Distance, targetTypes = array of AttributeName, priority } }
{ id = 'EngageTargetsInZone', params = { point = Vec2, zoneRadius = Distance, targetTypes, priority } }
{ id = 'EngageGroup', params = { <AttackGroup params>, priority } }
{ id = 'EngageUnit',  params = { <AttackUnit params>,  priority } }
{ id = 'AWACS',  params = {} }
{ id = 'Tanker', params = {} }
```

`maxDist` is measured from the target to the route leg; anything farther is ignored.

### Ground

```lua
{ id = 'EWR', params = {} }   -- EW radar feeds contacts to friendlies
```

### Airborne and ground

```lua
{ id = 'FAC_EngageGroup', params = { groupId, weaponType, designation, datalink, priority } }
{ id = 'FAC', params = { radius = Distance, priority } }
```

(Note: the ED docs show `FAC_EngageGroup` with `id = 'FAC_AttackGroup'` — a documentation typo; use `'FAC_EngageGroup'`.)

---

## Special tasks

### ControlledTask — task plus stop condition
```lua
{ id = 'ControlledTask', params = { task = Task, stopCondition = StopCondition } }

StopCondition = {
  time = Time,             -- stop once current time > time
  userFlag = string,
  userFlagValue = boolean, -- stop when flag == value
  condition = string,      -- Lua source wrapped as: function() return <condition> end
  duration = Time,         -- stop when the task has run longer than this
  lastWaypoint = number,   -- enroute tasks only: stop after switching past this waypoint
}
```
Every sub-condition is optional and they are OR-ed; all are polled periodically.

### ComboTask — run tasks in order
```lua
{ id = 'ComboTask', params = { tasks = { [1] = Task, [2] = Task, ... } } }
```
A waypoint's ME action list is a ComboTask. It can only hold **tasks** — to include a Command or a behaviour option, wrap it in WrappedAction.

### WrappedAction — a command as a task
```lua
{ id = 'WrappedAction', params = { action = Command } }
```

---

## Commands

Instant, zero-duration actions. `ctl:setCommand(command)`.

```lua
{ id = 'NoAction', params = {} }

{ id = 'Script', params = { command = string } }         -- Lua source to run

{ id = 'SetCallsign', params = { callname = number, number = number } }
{ id = 'SetFrequency', params = { frequency = number, modulation = enum radio.modulation } }  -- Hz

{ id = 'SwitchWaypoint', params = { fromWaypointIndex = number, goToWaypointIndex = number } }
{ id = 'StopRoute', params = { value = boolean } }        -- true stops, false resumes
{ id = 'SwitchAction', params = { actionIndex = number } } -- 1..N in the waypoint action list

{ id = 'SetInvisible', params = { value = boolean } }      -- invisible to enemy AI
{ id = 'SetImmortal',  params = { value = boolean } }

{ id = 'ActivateBeacon', params = { type = number, system = number,
                                    name = string, callsign = string, frequency = number } }
{ id = 'DeactivateBeacon', params = {} }

{ id = 'EPLRS', params = { value = boolean, groupId = number } }
```

`SwitchWaypoint`, `StopRoute` and `SwitchAction` only take effect while the `Mission` task is active. `SetCallsign` applies to western hierarchical callsigns `[callname][flight][aircraft]` only. Only one beacon can be active per aircraft — activating a new one deactivates the old. EPLRS on an airborne group affects all aircraft; on a vehicle group only the first unit (and `groupId` sets its track number).

### Beacon types (`./Scripts/World/Radio/BeaconTypes.lua`)

```
NULL 0, VOR 1, DME 2, VOR_DME 3, TACAN 4, VORTAC 5, HOMER 8, RSBN 32,
BROADCAST_STATION 1024, AIRPORT_HOMER 4104, AIRPORT_HOMER_WITH_MARKER 4136,
ILS_FAR_HOMER 16408, ILS_NEAR_HOMER 16456, ILS_LOCALIZER 16640,
ILS_GLIDESLOPE 16896, NAUTICAL_HOMER 32776
```

### Beacon systems (`./Scripts/World/Radio/BeaconSites.lua`, table `SystemName`)

```
PAR_10 = 1, RSBN_5 = 2, TACAN = 3, TACAN_TANKER = 4,
ILS_LOCALIZER = 5, ILS_GLIDESLOPE = 6, BROADCAST_STATION = 7
```

### Callname identifiers (`./Scripts/Database/db_callnames.lua`)

| Aircraft | | AWACS | | Tanker | | Ground JTAC | |
|---|---|---|---|---|---|---|---|
| Enfield | 1 | Overlord | 1 | Texaco | 1 | Axeman | 1 |
| Springfield | 2 | Magic | 2 | Arco | 2 | Darknight | 2 |
| Uzi | 3 | Wizard | 3 | Shell | 3 | Warrior | 3 |
| Colt | 4 | Focus | 4 | | | Pointer | 4 |
| Dodge | 5 | Darkstar | 5 | | | Eyeball | 5 |
| Ford | 6 | | | | | Moonbeam | 6 |
| Chevy | 7 | | | | | Whiplash | 7 |
| Pontiac | 8 | | | | | Finger | 8 |
| Hawg | 9 | | | | | Pinpoint | 9 |
| Boar | 10 | | | | | Ferret | 10 |
| Pig | 11 | | | | | Shaba | 11 |
| Tusk | 12 | | | | | Playboy | 12 |
| | | | | | | Hammer | 13 |
| | | | | | | Jaguar | 14 |
| | | | | | | Deathstar | 15 |
| | | | | | | Anvil | 16 |
| | | | | | | Firefly | 17 |
| | | | | | | Mantis | 18 |
| | | | | | | Badger | 19 |

Different groups may share a callname identifier — no conflict, because such callnames cannot be used by units of the same type.

---

## Behaviour options

Global per-controller parameters affecting every task it performs.

```lua
OptionId    = AI.Option.Air.id.X  | AI.Option.Ground.id.X | AI.Option.Naval.id.X
OptionValue = AI.Option.Air.val[X].Y | ...

ctl:setOption(optionId, optionValue)
```

### Airborne

| Option | Values |
|---|---|
| `AI.Option.Air.id.NO_OPTION` | — |
| `AI.Option.Air.id.ROE` | `WEAPON_FREE`, `OPEN_FIRE_WEAPON_FREE`, `OPEN_FIRE`, `RETURN_FIRE`, `WEAPON_HOLD` |
| `AI.Option.Air.id.REACTION_ON_THREAT` | `NO_REACTION`, `PASSIVE_DEFENCE`, `EVADE_FIRE`, `BYPASS_AND_ESCAPE`, `ALLOW_ABORT_MISSION` |
| `AI.Option.Air.id.RADAR_USING` | `NEVER`, `FOR_ATTACK_ONLY`, `FOR_SEARCH_IF_REQUIRED`, `FOR_CONTINUOUS_SEARCH` |
| `AI.Option.Air.id.FLARE_USING` | `NEVER`, `AGAINST_FIRED_MISSILE`, `WHEN_FLYING_IN_SAM_WEZ`, `WHEN_FLYING_NEAR_ENEMIES` |
| `AI.Option.Air.id.FORMATION` | packed formation code, see below |
| `AI.Option.Air.id.RTB_ON_BINGO` | `true` / `false` |
| `AI.Option.Air.id.SILENCE` | `true` / `false` |

Values are under `AI.Option.Air.val.<OPTION>.<VALUE>`, e.g. `AI.Option.Air.val.ROE.WEAPON_HOLD`.

### Ground

| Option | Values |
|---|---|
| `AI.Option.Ground.id.NO_OPTION` | — |
| `AI.Option.Ground.id.ROE` | `OPEN_FIRE`, `RETURN_FIRE`, `WEAPON_HOLD` |
| `AI.Option.Ground.id.DISPERSE_ON_ATTACK` | `true` / `false` |
| `AI.Option.Ground.id.ALARM_STATE` | `AUTO`, `GREEN`, `RED` |

### Naval

| Option | Values |
|---|---|
| `AI.Option.Naval.id.NO_OPTION` | — |
| `AI.Option.Naval.id.ROE` | `OPEN_FIRE`, `RETURN_FIRE`, `WEAPON_HOLD` |

### Formation code

An option value can only be a number or boolean, so the three formation sub-parameters are packed into one 4-byte number:

```
[2 bytes formation type][1 byte orientation][1 byte variant]
```

Types (`./Scripts/Database/db_formations.lua`):

```lua
NO_FORMATION = 0,
-- airplanes
LINE_ABREAST = 1, TRAIL = 2, WEDGE = 3, ECHELON_RIGHT = 4, ECHELON_LEFT = 5,
FINGER_FOUR = 6, SPREAD_FOUR = 7,
-- helicopters
HEL_WEDGE = 8, HEL_ECHELON = 9, HEL_FRONT = 10, HEL_COLUMN = 11,
MAX = 12
```

- **Orientation**: all defined formations are right-oriented; set the orientation byte to `1` to mirror left.
- **Variant**: 1..N; `0` selects the default.
  - Airplane `Trail`, `Wedge`, `Echelon Right`, `Echelon Left`, `Finger Four`, `Spread Four`: two variants, "Open" and "Close" (default); orientation not variable.
  - Helicopter `Echelon`: three variants, `50x70`, `50x300` (default), `50x600`; orientation variable.
  - Helicopter `Front`: variants `interval 300` (default), `interval 600`; orientation variable.
  - All others: no variants, fixed orientation.
