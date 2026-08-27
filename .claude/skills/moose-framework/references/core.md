# MOOSE Core

Mission plumbing. Docs: `Core.<Class>.html` on <https://flightcontrol-master.github.io/MOOSE_DOCS/Documentation/index.html>.

## SPAWN — `Core.Spawn.html`

Respawns a Mission Editor template group. The template is normally **late-activated** so it never appears by itself.

### Constructors

```lua
SPAWN:New("Template Name")
SPAWN:NewWithAlias("Template Name", "Bandit")     -- spawned groups named "Bandit#001"
SPAWN:NewFromTemplate(templateTable, "Name")      -- from a raw group table
```

### Init* — configure before spawning (chainable, all return self)

| Group | Methods |
|---|---|
| Limits & repeat | `InitLimit(alive, total)`, `InitRepeat()`, `InitRepeatOnLanding()`, `InitRepeatOnEngineShutDown()`, `StopRepeat()` |
| Identity | `InitCoalition()`, `InitCountry()`, `InitCategory()`, `InitLivery()`, `InitSkill()`, `InitCallSign()`, `InitModex()`, `InitKeepUnitNames()` |
| Placement | `InitPositionCoordinate()`, `InitPositionVec2()`, `InitHeading()`, `InitGroupHeading()`, `InitArray()`, `InitRandomizePosition()`, `InitRandomizeZones()`, `InitAirbase()` |
| Composition | `InitGrouping(n)`, `InitRandomizeUnits()`, `InitRandomizeTemplate()`, `InitRandomizeTemplatePrefixes()`, `InitRandomizeRoute()` |
| Behaviour | `InitAIOnOff()`, `InitLateActivated()`, `InitUnControlled()`, `InitCleanUp(seconds)`, `InitSpeedKnots/Kph/Mps()`, `InitDelayOnOff()` |
| Visibility | `InitHiddenOnMap()`, `InitHiddenOnMFD()`, `InitHiddenOnPlanner()` |
| Radio/datalink | `InitRadioFrequency()`, `InitRadioModulation()`, `InitSTN()`, `InitSADL()` |

### Spawn* — actually create

```lua
Spawn()                       SpawnWithIndex(i)
SpawnInZone(zone, randomize)  SpawnFromCoordinate(coord)
SpawnFromVec2/Vec3()          SpawnFromUnit(unit)   SpawnFromStatic(static)
SpawnAtAirbase(airbase, takeoffType, parkingSpot)
SpawnAtParkingSpot()          ParkAtAirbase()
SpawnScheduled(interval, variance)   SpawnScheduleStart()   SpawnScheduleStop()
```

Takeoff types come from `SPAWN.Takeoff` / `GROUP.Takeoff`: hot, cold, runway, air.

### Hooks and queries

```lua
sp:OnSpawnGroup(function(group) ... end)      -- called for each spawned GROUP
sp:GetFirstAliveGroup()  sp:GetLastAliveGroup()  sp:GetNextAliveGroup(index)
sp:GetGroupFromIndex(i)  sp:GetSpawnIndexFromGroup(group)
```

`InitLimit(alive, total)` is effectively mandatory on any scheduled spawn — the alive cap is what stops a mission filling up.

**`SPAWN_STATIC`** (`Core.SpawnStatic.html`) is the equivalent for static objects.

## SET_* — live filtered collections — `Core.Set.html`

Variants: `SET_GROUP`, `SET_UNIT`, `SET_CLIENT`, `SET_STATIC`, `SET_AIRBASE`, `SET_ZONE`, `SET_SCENERY`, `SET_CARGO`, `SET_OPSGROUP`, `SET_PLAYER`.

```lua
local set = SET_GROUP:New()
  :FilterCoalitions("red")          -- "red" | "blue" | "neutral", or a table
  :FilterCategoryGround()           -- or FilterCategories{"plane","helicopter"}
  :FilterCountries("RUSSIA")
  :FilterPrefixes("Bandit")         -- group-name prefix — the workhorse filter
  :FilterZones({ zone })
  :FilterFunction(function(g) return g:GetSize() > 2 end)
  :FilterActive()
  :FilterStart()                    -- live, event-driven. WITHOUT THIS THE SET DOES NOT UPDATE.
```

`FilterOnce()` takes a one-off snapshot instead. `FilterStop()` stops updating. `FilterClear()` empties.

### Using a set

```lua
set:Count()             set:CountAlive()        set:GetSet()      set:GetSetObjects()
set:GetRandom()         set:GetFirst()          set:GetClosestGroup(coord)
set:ForEachGroup(fn)    set:ForEachGroupAlive(fn)
set:ForEachGroupCompletelyInZone(zone, fn)      set:ForEachGroupNotInZone(zone, fn)
set:AnyInZone(zone)     set:AllCompletelyInZone(zone)   set:NoneInZone(zone)
set:CountInZone(zone)   set:GetThreatLevelMax()
set:GetSetUnion(other)  set:GetSetIntersection(other)   set:GetSetComplement(other)
set:OnAfterAdded(fn)    set:OnAfterRemoved(fn)          -- membership change hooks
```

Sets are the idiomatic MOOSE answer to "all the X" — build one and let it maintain itself rather than re-scanning `coalition.getGroups` on a timer.

## ZONE — `Core.Zone.html`

| Class | Shape |
|---|---|
| `ZONE` | named ME trigger zone (circle) |
| `ZONE_RADIUS` | circle built in script |
| `ZONE_POLYGON` / `ZONE_POLYGON_BASE` | polygon, often from an ME quad zone or a group's route |
| `ZONE_UNIT` / `ZONE_GROUP` | zone that moves with a unit/group |
| `ZONE_AIRBASE` | around an airbase |
| `ZONE_OVAL` | oval |
| `SET_ZONE` | collection of zones |

```lua
local z = ZONE:New("TARGET")                    -- from the Mission Editor
local z2 = ZONE_RADIUS:New("bubble", vec2, 5000)

z:GetCoordinate()   z:GetVec2()   z:GetRandomPointVec2()   z:GetRandomCoordinate()
z:IsVec2InZone(v)   z:IsCoordinateInZone(c)
z:GetBoundingSquare()  z:Get2DDistance(coord)
z:DrawZone(coalitionSide, color, alpha)         -- visible on the F10 map
z:BoundZone()                                    -- physical markers on the ground
z:Trigger(objects)                               -- fires EnteredZone / LeftZone events
```

Checking membership is usually done from the other side: `GROUP:IsCompletelyInZone(zone)`, `UNIT:IsInZone(zone)`, or a `SET_*` zone filter.

## COORDINATE / POINT — `Core.Point.html`

The MOOSE position type. Prefer it over raw `Vec2`/`Vec3` — it carries the conversions and the trig.

```lua
local c = COORDINATE:New(x, y, z)
local c = COORDINATE:NewFromVec2(v2)   -- also NewFromVec3
local c = group:GetCoordinate()

c:GetVec2()  c:GetVec3()  c:GetLandHeight()  c:GetSurfaceType()
c:Get2DDistance(other)    c:Get3DDistance(other)
c:GetBearingTo(other)     c:HeadingTo(other)
c:Translate(distance, angleDegrees)               -- point at a bearing/range
c:SetAltitude(m)          c:GetRandomCoordinateInRadius(max, min)
c:IsLOS(other)

c:ToStringLLDMS()  c:ToStringLLDDM()  c:ToStringMGRS()  c:ToStringBULLS(coalition)
c:ToStringBRAA(fromCoord)
c:MarkToCoalition(text, side)   c:MarkToAll(text)
c:SmokeRed()  c:FlareWhite()   c:Explosion(power)  c:IlluminationBomb()
c:CircleToAll(radius)  c:LineToAll(endCoord)  c:TextToAll(text)
```

`POINT_VEC3` / `POINT_VEC2` are the older names; `COORDINATE` is what to write in new code.

## SCHEDULER and TIMER — `Core.Scheduler.html`, `Core.Timer.html`

```lua
local sch = SCHEDULER:New(nil, function(a, b) ... end, { a, b }, 10, 60, 0.1)
--                        obj  function              args     start repeat randomization
sch:Stop()   sch:Start()

-- Every BASE-derived object also has:
obj:ScheduleOnce(delay, fn, ...)
obj:ScheduleRepeat(start, interval, randomization, stop, fn, ...)
obj:ScheduleStop(fn)

TIMER:New(fn, ...):Start(delay, interval, stopAfter)
```

The randomization factor jitters the interval — use it on anything spawning, so waves do not land on a metronome.

Unlike raw `timer.scheduleFunction`, a MOOSE scheduler repeats on its own; the function does not return the next time.

## MESSAGE — `Core.Message.html`

```lua
MESSAGE:New(text, duration, prefix, clearScreen):ToAll()
MESSAGE:New(text, 15):ToCoalition(coalition.side.RED)
MESSAGE:New(text, 15):ToGroup(group)
MESSAGE:New(text, 15):ToClient(client)
MESSAGE:NewType(text, MESSAGE.Type.Information)
```

## MENU — `Core.Menu.html`

```lua
MENU_COALITION:New(side, "Support")                       -- submenu
MENU_COALITION_COMMAND:New(side, "Request CAS", parent, fn, arg)
MENU_GROUP:New(group, "Ops")            MENU_GROUP_COMMAND:New(group, ...)
MENU_MISSION:New("Admin")               MENU_MISSION_COMMAND:New(...)
menu:Remove()   menu:RemoveSubMenus()
```

MOOSE menus are objects you keep and `:Remove()` — a real improvement over juggling raw `Path` values. `CLIENTMENU` (`Core.ClientMenu.html`) handles per-client menu trees that survive slot changes.

## EVENT and FSM — `Core.Event.html`, `Core.Fsm.html`

Any `BASE` object can handle DCS events by name:

```lua
obj:HandleEvent(EVENTS.Hit)
function obj:OnEventHit(EventData) ... end
```

`EventData` is a MOOSE-enriched table: `IniUnit`, `IniGroup`, `IniPlayerName`, `IniCoalition`, `TgtUnit`, `TgtGroup`, `Weapon`, `WeaponName`, `place`, plus the raw `id`. Wrapper objects are already unwrapped for you — the main reason to use MOOSE event handling over `world.addEventHandler`.

`EVENTS` enum: `Birth`, `Dead`, `Crash`, `Hit`, `Kill`, `Shot`, `Takeoff`, `Land`, `EngineStartup`, `EngineShutdown`, `PlayerEnterAircraft`, `PlayerLeaveUnit`, `Ejection`, `MarkAdded`, `MarkChange`, `MarkRemoved`, `BaseCaptured`, `UnitLost`, and the rest of the DCS event set.

**FSM** underpins most of MOOSE. Ops classes are all state machines, which is why they expose `OnAfter<Event>` hooks:

```lua
FSM:New()
fsm:SetStartState("Idle")
fsm:AddTransition("Idle", "Start", "Running")
fsm:AddTransition("Running", "Stop", "Idle")
function fsm:OnAfterStart(From, Event, To) ... end
fsm:Start()          -- calling the event name triggers the transition
```

`FSM_CONTROLLABLE`, `FSM_SET`, `FSM_PROCESS` are the variants bound to a group, a set, or a task process.

## DATABASE and USERFLAG

`_DATABASE` is the global registry MOOSE builds at load: every group, unit, client, airbase, static and template in the mission. Sets query it. Usually you touch it only through `SET_*`, but `_DATABASE:GetGroup(name)` and friends exist.

```lua
USERFLAG:New("MyFlag"):Set(1)
USERFLAG:New("MyFlag"):Get()
USERFLAG:New("MyFlag"):Is(1)
```

Bridges script logic to Mission Editor triggers, which is often the cleanest way to hand off to ME-authored effects.

## Other Core worth knowing

| Class | Use |
|---|---|
| `Core.Beacon` | TACAN/ICLS/homers on a unit |
| `Core.Spot` | laser/IR designation with lifetime management |
| `Core.Astar` | pathfinding over a node graph |
| `Core.Pathline` | recorded paths |
| `Core.Condition` | reusable boolean conditions for Ops classes |
| `Core.Goal` | goal/score tracking |
| `Core.Report` | building multi-line message text |
| `Core.Settings` | per-player units (metric/imperial), coordinate format |
| `Core.TextAndSound` | localisable text plus sound file pairs |
| `Core.MarkerOps_Base` | react to F10 map markers as commands |
