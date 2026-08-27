# DCS Object Classes

Hierarchy:

```
Object
├── CoalitionObject
│   ├── Unit          (final)
│   ├── Weapon        (final)
│   ├── Airbase       (final)
│   └── StaticObject  (final)
└── SceneryObject     (final)

Group     (not an Object; container of Units)
Controller
Spot      (final)
```

Objects are emulated classes: a Lua table `{ id_ = <handle> }` with the class table as metatable. Member functions take the object as first argument, so `unit:getLife()` == `Unit.getLife(unit)`. `LuaClass.createFor/create/cast` and the global `class(tbl, parent)` (in `./Scripts/Common/LuaClass.lua`) let you declare your own classes the same way; single inheritance only via `parentClass_`.

## Object

```lua
Object.Category = { UNIT, WEAPON, STATIC, SCENERY, BASE }

Object.Desc = extends Desc { life = number, box = Box3 }

boolean  obj:isExist()
         obj:destroy()          -- vanishes, no damage, no event; remote objects not supported
enum     obj:getCategory()
TypeName obj:getTypeName()
Desc     obj:getDesc()
boolean  obj:hasAttribute(AttributeName)
string   obj:getName()          -- Mission Editor name
Vec3     obj:getPoint()
Position3 obj:getPosition()
Vec3     obj:getVelocity()
boolean  obj:inAir()
```

`destroy()` generating **no event** matters: `S_EVENT_DEAD` will not fire, so cleanup logic keyed on events must be invoked manually.

## CoalitionObject

```lua
enum coalition.side co:getCoalition()
enum country.id     co:getCountry()
```

## Unit

```lua
Unit.Category        = { AIRPLANE, HELICOPTER, GROUND_UNIT, SHIP, STRUCTURE }
Unit.RefuelingSystem = { BOOM_AND_RECEPTACLE, PROBE_AND_DROGUE }
Unit.SensorType      = { OPTIC, RADAR, IRST, RWR }
Unit.OpticType       = { TV, LLTV, IR }
Unit.RadarType       = { AS, SS }   -- air search / surface-land search
```

### Static

```lua
Unit Unit.getByName(string name)   -- nil if absent/destroyed; sees non-activated units
```

### Members

```lua
boolean    u:isActive()
string     u:getPlayerName()   -- nil when AI-controlled
Unit.ID    u:getID()
number     u:getNumber()       -- number in group; stable, gaps stay after deaths
Controller u:getController()   -- nil for ground/naval units (group controller only)
Group      u:getGroup()
string     u:getCallsign()     -- localised
number     u:getLife()         -- dead units have life <= 1.0
number     u:getLife0()
number     u:getFuel()         -- 0.0–1.0 internal; >1.0 with drop tanks
Unit.Ammo  u:getAmmo()
Unit.Sensors u:getSensors()
boolean    u:hasSensors(sensorType, ...)
boolean, Object u:getRadar()   -- (any radar on?, tracked object or nil)
Unit.Desc  u:getDesc()
```

`hasSensors` extra args narrow by subtype and are preferred over `getSensors()` when you only need a yes/no:

```lua
unit:hasSensors(Unit.SensorType.OPTIC, Unit.OpticType.LLTV, Unit.OpticType.IR)
unit:hasSensors(Unit.SensorType.RADAR, Unit.RadarType.AS)
```

### Descriptors

```lua
Unit.Desc extends Object.Desc = { category, massEmpty, speedMax }
Unit.DescAircraft extends Unit.Desc = { fuelMassMax, range, Hmax, VyMax, NyMin, NyMax, tankerType }
Unit.DescAirplane extends Unit.DescAircraft = { speedMax0, speedMax10K }
Unit.DescHelicopter extends Unit.DescAircraft = { HmaxStat }
Unit.DescVehicle extends Unit.Desc = { maxSlopeAngle, riverCrossing }
Unit.DescShip extends Unit.Desc = {}

Unit.AmmoItem = { desc = Weapon.Desc, count = number }
Unit.Ammo = array of Unit.AmmoItem

Unit.Sensor = { typeName = TypeName, type = enum Unit.SensorType }
Unit.Optic  extends Unit.Sensor = { opticType }
Unit.Radar  extends Unit.Sensor = {
  detectionDistanceRBM,   -- RCS=1 m², real-beam mapping; nil if no surface search
  detectionDistanceHRM,   -- nil if no HRM
  detectionDistanceAir = { upperHemisphere = { headOn, tailOn },
                           lowerHemisphere = { headOn, tailOn } },  -- nil if no air search
}
Unit.IRST extends Unit.Sensor = { detectionDistanceIdle, detectionDistanceMaximal,
                                  detectionDistanceAfterburner }
Unit.RWR  extends Unit.Sensor = {}

Sensors = { [Unit.SensorType.OPTIC] = array or nil, [RADAR] = ..., [IRST] = ..., [RWR] = ... }
```

`getAmmo()` returns `nil` (not an empty table) for a unit with no ammunition — nil-check before iterating.

## Group

```lua
Group.Category = { AIRPLANE, HELICOPTER, GROUND, SHIP }   -- note: no STRUCTURE

Group Group.getByName(string name)

boolean g:isExist()
        g:destroy()          -- destroys group and all units
enum    g:getCategory()
enum    g:getCoalition()
string  g:getName()
Group.ID g:getID()
Unit    g:getUnit(number unitNumber)   -- nil if that unit is gone
number  g:getSize()                    -- INITIAL size; never shrinks
array of Unit g:getUnits()             -- living units only
Controller g:getController()
```

`getSize()` is the initial size and bounds the `unitNumber` accepted by `getUnit()`. To count survivors use `#g:getUnits()`.

## Weapon

```lua
Weapon.Category      = { SHELL, MISSILE, ROCKET, BOMB }
Weapon.GuidanceType  = { INS, IR, RADAR_ACTIVE, RADAR_SEMI_ACTIVE, RADAR_PASSIVE, TV, LASER, TELE }
Weapon.MissileCategory = { AAM, SAM, BM, ANTI_SHIP, CRUISE, OTHER }
Weapon.WarheadType   = { AP, HE, SHAPED_EXPLOSIVE }

Unit        w:getLauncher()
Object      w:getTarget()   -- nil for unguided, or guided weapons aimed at a ground point
Weapon.Desc w:getDesc()
```

### Weapon.flag — bitmask used by `weaponType` in tasks

```lua
LGB, TvGB, SNSGB,
HEBomb, Penetrator, NapalmBomb, FAEBomb, ClusterBomb, Dispencer, CandleBomb, ParachuteBomb,
GuidedBomb = LGB + TvGB + SNSGB,
AnyUnguidedBomb = HEBomb + Penetrator + NapalmBomb + FAEBomb + ClusterBomb + Dispencer + CandleBomb + ParachuteBomb,
AnyBomb = GuidedBomb + AnyUnguidedBomb,

LightRocket, MarkerRocket, CandleRocket, HeavyRocket,
AnyRocket = LightRocket + HeavyRocket + MarkerRocket + CandleRocket,

AntiRadarMissile, AntiShipMissile, AntiTankMissile, FireAndForgetASM, LaserASM, TeleASM, CruiseMissile,
GuidedASM = LaserASM + TeleASM,
TacticASM = GuidedASM + FireAndForgetASM,
AnyASM = AntiRadarMissile + AntiShipMissile + AntiTankMissile + FireAndForgetASM + GuidedASM + CruiseMissile,

SRAAM, MRAAM, LRAAM, IR_AAM, SAR_AAM, AR_AAM,
AnyAAM = IR_AAM + SAR_AAM + AR_AAM + SRAAM + MRAAM + LRAAM,
AnyMissile = AnyASM + AnyAAM,
AnyAutonomousMissile = IR_AAM + AntiRadarMissile + AntiShipMissile + FireAndForgetASM + CruiseMissile,

GUN_POD, BuiltInCannon, Cannons = GUN_POD + BuiltInCannon,

AnyAGWeapon = BuiltInCannon + GUN_POD + AnyBomb + AnyRocket + AnyASM,
AnyAAWeapon = BuiltInCannon + GUN_POD + AnyAAM,
UnguidedWeapon = Cannons + BuiltInCannon + GUN_POD + AnyUnguidedBomb + AnyRocket,
GuidedWeapon = GuidedBomb + AnyASM + AnyAAM,
AnyWeapon = AnyBomb + AnyRocket + AnyMissile + Cannons,
MarkerWeapon = MarkerRocket + CandleRocket + CandleBomb,
ArmWeapon = AnyWeapon - MarkerWeapon
```

### Weapon descriptors

```lua
Weapon.Desc extends Object.Desc = {
  category = enum Weapon.Category,
  warhead = { type, mass, caliber,
              explosiveMass,                 -- HE and AP(+HE) only
              shapedExplosiveMass,           -- shaped charge only
              shapedExplosiveArmorThickness },
}
Weapon.DescMissile extends Weapon.Desc = { guidance, rangeMin, rangeMaxAltMin, rangeMaxAltMax,
                                           altMin, altMax, Nmax, fuseDist }
Weapon.DescRocket  extends Weapon.Desc = { distMin, distMax }
Weapon.DescBomb    extends Weapon.Desc = { guidance, altMin, altMax }
```

## Airbase

```lua
Airbase.Category = { AIRDROME, HELIPAD, SHIP }
Airbase.Desc = extends Desc { category }

Airbase      Airbase.getByName(string name)
Airbase.Desc Airbase.getDescByName(TypeName typeName)

Unit         ab:getUnit()      -- ships only
Airbase.ID   ab:getID()        -- used by AI tasks to refer to a base whether spawned or not
string       ab:getCallsign()  -- localised
Airbase.Desc ab:getDesc()
```

Airdrome types are unique; helipads and ships are not.

## StaticObject

```lua
StaticObject.Desc = Unit.Desc   -- statics are passive Units

StaticObject StaticObject.getByName(string name)
StaticObject.ID so:getID()
StaticObject.Desc so:getDesc()
```

## SceneryObject

Extends `Object`, adds nothing. `SceneryObject.Desc = Unit.Desc`. Reachable via `world.searchObjects` with `Object.Category.SCENERY` — the way to find and damage map buildings.

## Spot — laser / IR designation

```lua
Spot.Category = { INFRA_RED, LASER }

Spot Spot.createInfraRed(Object source, Vec3 localPoint_or_nil, Vec3 point)
Spot Spot.createLaser(Object source, Vec3 localPoint_or_nil, Vec3 point, number laserCode)

     spot:destroy()
enum spot:getCategory()
Vec3 spot:getPoint()
number spot:getCode()
     spot:setPoint(Vec3 point)
     spot:setCode(number code)
```

`localPoint` is the emitter offset in the source object's reference frame; `nil` uses the object origin. Spots persist until destroyed — hold the handle and destroy it when the designating unit dies, otherwise the beam is orphaned. Move the spot each tick (scheduled function) to track a moving target.

## Controller.Detection

```lua
Controller.Detection = { VISUAL, OPTIC, RADAR, IRST, RWR, DLINK }

detected, visible, lastTime, type, distance, lastPos, lastVel =
  ctl:isTargetDetected(Object target, detection1, ..., detectionN)  -- methods optional
```

Return semantics:

| Value | Meaning |
|---|---|
| `detected` | target is detected at all |
| `visible` | only meaningful if detected — seen right now |
| `type` | only if detected — target type is known |
| `distance` | only if detected — range is known |
| `lastTime` / `lastPos` / `lastVel` | only meaningful if `visible` is false |

```lua
DetectedTarget  = { object = Object, visible = boolean, type = boolean, distance = boolean }
DetectedTargets = array of DetectedTarget

DetectedTargets ctl:getDetectedTargets(detection1, ..., detectionN)  -- methods optional
                ctl:knowTarget(Object object, boolean type, boolean distance)
```

With no detection methods listed, "any method" is used. `knowTarget` injects knowledge into the AI — the way to script cueing from an off-board sensor.
