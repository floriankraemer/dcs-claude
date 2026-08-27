# MOOSE Wrapper Classes

OO shells over DCS objects. Docs: `Wrapper.<Class>.html`.

Hierarchy:

```
BASE
└── OBJECT
    └── IDENTIFIABLE
        └── POSITIONABLE
            └── CONTROLLABLE      -- tasking, options, routing live here
                ├── GROUP
                └── UNIT
                    └── CLIENT    -- a player-occupiable slot
            ├── STATIC
            ├── AIRBASE
            └── SCENERY
```

`CONTROLLABLE` is where the interesting methods are defined — `GROUP` and `UNIT` both inherit them, so most `GROUP:Task*` methods work on a `UNIT` too (subject to the DCS rule that ground/naval units have no unit-level controller).

## Finding and validity

```lua
GROUP:FindByName("CAP 1")          UNIT:FindByName("CAP 1-1")
CLIENT:FindByName("Player Slot")   AIRBASE:FindByName("Batumi")
STATIC:FindByName("Depot")
grp:GetDCSObject()                 -- unwrap to the raw DCS object

grp:IsAlive()      -- nil if the object is gone; false if not yet activated
grp:IsExist()
```

`IsAlive()` returning `nil` vs `false` matters: `nil` means gone, `false` means a late-activated group that has not spawned. Test explicitly rather than relying on truthiness.

## GROUP — state

```lua
GetName()  GetID()  GetTypeName()  GetCategory()  GetCategoryName()
GetCoalition()  GetCountry()  IsRed()  IsBlue()  IsNeutral()
GetSize()  GetInitialSize()  CountAliveUnits()  GetUnits()  GetUnit(n)
GetFirstUnitAlive()  GetPlayerUnits()  GetPlayerCount()  GetPlayerNames()
GetCoordinate()  GetVec2()  GetVec3()  GetAverageCoordinate()  GetHeading()
GetVelocityKNOTS()  GetVelocityKMH()  GetVelocityMPS()  GetAltitude()  GetHeight()
GetFuel()  GetFuelMin()  GetFuelAvg()  GetAmmunition()  GetLife()  GetLife0()
IsAir()  IsAirPlane()  IsHelicopter()  IsGround()  IsShip()  IsSubmarine()
IsAirborne()  IsAlive()  IsActive()  IsPlayer()  AllOnGround()
IsSAM()  IsAAA()  GetAttribute(attr)  GetThreatLevel()  CalculateThreatLevelA2G()
GetNatoReportingName()  GetSkill()  GetCallsign()  GetCustomCallSign()
```

Zone tests:

```lua
IsInZone(zone)  IsCompletelyInZone(zone)  IsPartlyInZone(zone)  IsNotInZone(zone)
IsAnyInZone(zone)  CountInZone(zone)
```

Detection:

```lua
IsTargetDetected(target)   IsUnitDetected(unit)   IsGroupDetected(group)
GetDetectedTargets()       GetDetectedUnitSet()   GetDetectedGroupSet()
```

`GetDetectedUnitSet()` handing back a `SET_UNIT` is the pleasant part — MOOSE converts the raw detection list into a set you can filter.

## GROUP — lifecycle

```lua
Activate(delay)   Deactivate()   Destroy(genEvent, delay)
SetAIOn()  SetAIOff()  SetAIOnOff(bool)
ClearTasks()  ClearState()
```

`Destroy(true)` generates a DEAD event, unlike the raw `Object:destroy()` — use it when your own event-driven bookkeeping needs to see the death.

## GROUP — tasking

MOOSE builds the DCS task table for you. `Task*` methods **return a task**; you then assign it.

```lua
local task = grp:TaskAttackGroup(targetGroup)
grp:SetTask(task, delay)      -- replace current task
grp:PushTask(task, delay)     -- push onto the queue
```

Task builders:

| Category | Methods |
|---|---|
| Air-to-ground | `TaskAttackGroup`, `TaskAttackUnit`, `TaskAttackMapObject`, `TaskBombing`, `TaskCarpetBombing`, `TaskBombingRunway`, `TaskStrafing`, `TaskFireAtPoint` |
| Air | `TaskOrbit`, `TaskOrbitCircle`, `TaskOrbitCircleAtVec2`, `TaskRefueling`, `TaskFollow`, `TaskFollowBigFormation`, `TaskEscort`, `TaskRecoveryTanker` |
| Landing / ground | `TaskLandAtZone`, `TaskLandAtVec2`, `TaskHold`, `TaskHoldPosition`, `TaskGroundOnRoad`, `TaskGroundOnRailRoads`, `TaskGroundEscort` |
| Transport | `TaskEmbarking`, `TaskEmbarkToTransport`, `TaskDisembarking` |
| Routing | `TaskRoute`, `TaskRouteToVec2`, `TaskRouteToZone`, `TaskMission` |
| Structure | `TaskCombo`, `TaskControlled`, `TaskCondition`, `TaskWrappedAction`, `TaskFunction`, `TaskEmptyTask` |
| FAC | `TaskFAC_AttackGroup` |
| Aerobatics | `TaskAerobatics` plus per-manoeuvre builders (`...Loop`, `...Immelmann`, `...SplitS`, `...BarrelRoll`, …) |

`TaskFunction` is the important one: it calls **your Lua function** when the AI reaches that point in its task list — the standard way to hook mission logic to waypoints.

```lua
local combo = grp:TaskCombo({
  grp:TaskOrbitCircle(6000, 180, coord),
  grp:TaskFunction("MyMission.OnStation", "extra arg"),
})
grp:SetTask(combo)
```

En-route tasks (permit engagement alongside the main task):

```lua
EnRouteTaskEngageTargets  EnRouteTaskEngageTargetsInZone  EnRouteTaskEngageGroup
EnRouteTaskEngageUnit     EnRouteTaskCAP   EnRouteTaskSEAD   EnRouteTaskAntiShip
EnRouteTaskAWACS          EnRouteTaskTanker   EnRouteTaskEWR
EnRouteTaskFAC            EnRouteTaskFAC_EngageGroup
```

## GROUP — behaviour options

Named wrappers over `Controller.setOption`, which is most of why people use MOOSE for AI:

```lua
OptionROEWeaponFree()      OptionROEOpenFire()        OptionROEOpenFireWeaponFree()
OptionROEReturnFire()      OptionROEHoldFire()
OptionROTNoReaction()      OptionROTPassiveDefense()  OptionROTEvadeFire()  OptionROTVertical()
OptionAlarmStateAuto()     OptionAlarmStateGreen()    OptionAlarmStateRed()
OptionDisperseOnAttack()   OptionEngageRange(percent)
OptionRTBBingoFuel(bool)   OptionRTBAmmo(bool)        OptionProhibitAfterburner(bool)
OptionKeepWeaponsOnThreat()  OptionAllowJettisonWeaponsOnThreat()
OptionECM_Never()  OptionECM_OnlyLockByRadar()  OptionECM_DetectedLockByRadar()  OptionECM_AlwaysOn()
SetOptionRadarUsingNever()  SetOptionRadarUsingForAttackOnly()
SetOptionRadarUsingForSearchIfRequired()  SetOptionRadarUsingForContinousSearch()
OptionAAAMinFiringHeightMeters()  OptionAAAMaxFiringHeightMeters()
SetOptionRadioSilence()  SetOptionRadioContact()  SetOptionRadioEngage()  SetOptionRadioKill()
SetOptionLandingStraightIn()  SetOptionLandingOverheadBreak()  OptionPreferVerticalLanding()
```

Every `Option*` has an `...Possible()` sibling that reports whether the option applies to that group type — worth checking before setting options on a mixed set.

## GROUP — commands and routing

```lua
CommandSetCallsign()  CommandSetFrequency()  CommandSetImmortal()  CommandSetInvisible()
CommandSetUnlimitedFuel()  CommandActivateBeacon()  CommandDeactivateBeacon()
CommandActivateICLS()  CommandActivateACLS()  CommandActivateLink4()
CommandEPLRS()  CommandStopRoute()  CommandSwitchWayPoint()  CommandDoScript()
CommandSmokeON()  CommandSmokeOFF()

Route(waypoints, delay)   RouteAirTo(coord, altType, type, speed)
RouteGroundTo(coord, speed, formation)   RouteGroundOnRoad()   RouteGroundOnRailRoads()
RouteToVec2()  RouteToVec3()  RouteRTB(airbase)  RouteStop()  RouteResume()  RoutePush()
GetWayPoints()  SetTaskWaypoint()  CopyRoute()  GetTemplateRoutePoints()
```

`CopyRoute()` lifting a route off an existing ME group is how you make a spawned group fly a hand-drawn path without writing waypoint tables.

## UNIT

Everything `POSITIONABLE` offers, plus:

```lua
UNIT:FindByName(name)
GetGroup()  GetNumber()  GetPlayerName()  GetCallsign()
GetLife()  GetLife0()  GetFuel()  GetAmmunition()  GetSensors()  HasSensors()
GetRadar()  IsLasing()  GetSpot()  GetBeacon()  GetRadio()
GetThreatLevel()  IsAir()  IsGround()  IsShip()  IsActive()  IsAlive()
GetCoordinate()  GetVelocityKNOTS()  GetAltitude()  GetHeading()  GetPitch()  GetRoll()  GetAoA()
```

## CLIENT

A `UNIT` that a player can occupy. The class to use for anything player-facing.

```lua
CLIENT:FindByName("Player Slot")
client:IsAlive()   client:GetPlayerName()   client:GetGroup()
client:GetClientGroupName()   client:GetClientGroupUnit()
SET_CLIENT:New():FilterCoalitions("red"):FilterStart()   -- live slot roster
```

`SET_CLIENT` is the clean answer to "how many players are on my side right now" — better than iterating `coalition.getPlayers()` yourself, because it stays current and filters.

`Functional.ClientWatch` and `Core.ClientMenu` handle the awkward parts of players joining/leaving slots.

## AIRBASE

```lua
AIRBASE:FindByName(AIRBASE.Normandy.Evreux)     -- per-map name enums
airbase:GetCoordinate()   airbase:GetCoalition()   airbase:GetCategory()
airbase:GetParkingSpotsTable()   airbase:GetFreeParkingSpotsTable()
airbase:GetRunways()   airbase:GetActiveRunway()   airbase:GetZone()
airbase:SetActiveRunway()
```

`AIRBASE.<Map>.<Name>` enums (`AIRBASE.Normandy.*`, `AIRBASE.Caucasus.*`, …) avoid typo'd airfield strings — use them over raw literals.

## STATIC, SCENERY, WEAPON

```lua
STATIC:FindByName("Depot")        static:GetCoordinate()   static:Destroy()
SCENERY:FindByName(name, zone)    -- map objects; usually found via a zone scan
WEAPON  -- Wrapper.Weapon.html: in-flight weapon tracking, impact prediction
```

`Wrapper.Marker` wraps F10 map markers as objects (create, update, remove, react to changes). `Wrapper.Net` covers multiplayer server/player functions. `Wrapper.Storage` wraps warehouse inventories.
