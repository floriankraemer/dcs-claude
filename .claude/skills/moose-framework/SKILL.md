---
name: moose-framework
description: MOOSE — the Lua mission-design framework for DCS World. Object-oriented wrappers (GROUP, UNIT, CLIENT, AIRBASE), SPAWN, SET_* collections, ZONE, COORDINATE, SCHEDULER, MESSAGE, MENU, EVENT/FSM, and the high-level Ops layer (AUFTRAG, FLIGHTGROUP, AIRWING, CHIEF, CTLD, CSAR, AWACS, ATIS, MANTIS). Trigger on "MOOSE", "Moose.lua", "SPAWN:New", "SET_GROUP", "AUFTRAG", "OpsGroup", "ZONE:New", "SCHEDULER", "CTLD", "MANTIS", or any DCS mission script that loads the MOOSE framework. Pair with dcs-scripting-engine for the underlying API and lua for language craft.
---

# MOOSE

Object-oriented Lua framework layered on the DCS Mission Scripting Environment. Replaces most hand-written boilerplate — spawning, collections, zones, scheduling, menus, event dispatch — with classes.

Docs: <https://flightcontrol-master.github.io/MOOSE_DOCS/Documentation/index.html>
Class page URL pattern: `.../Documentation/<Module>.<Class>.html`, e.g. `Core.Spawn.html`, `Wrapper.Group.html`, `Ops.Auftrag.html`. Look a class up there before relying on a remembered signature — MOOSE is large, actively developed, and method names are precise.

## Decide first: do you need MOOSE at all?

MOOSE earns its place when the mission needs repeated spawning, dynamic sets of units, zone logic, or any of the Ops-level systems. It costs a ~4 MB script load and a dependency your mission cannot run without.

For a single scripted sequence with a handful of groups, the raw DCS API (see `dcs-scripting-engine`) is smaller and has no load-order requirements. Do not pull MOOSE in for one `SPAWN`.

Never mix frameworks casually: MOOSE, MIST and Skynet all hook the same events. Loading two is fine; duplicating the same responsibility across two is where missions break.

## Loading

`DO SCRIPT FILE` → `Moose.lua` (the single-file build), **before** any script that uses it, in its own trigger. Then your mission script in a later trigger.

Order matters and is the most common "MOOSE isn't working" cause. `MISSION START` triggers fire in the order they appear in the trigger list.

```lua
-- verify at the top of your script
if not SPAWN then
  env.error("MOOSE not loaded — check trigger order")
  return
end
env.info("MOOSE " .. tostring(_MOOSEVERSION or "?"))
```

## The layers

| Layer | What it is | Use for |
|---|---|---|
| **Wrapper** | Thin OO shells over DCS objects: `GROUP`, `UNIT`, `CLIENT`, `AIRBASE`, `STATIC`, `WEAPON`, `CONTROLLABLE`, `POSITIONABLE` | Everything. This is the base vocabulary. |
| **Core** | `SPAWN`, `SET_*`, `ZONE*`, `COORDINATE`/`POINT_VEC3`, `SCHEDULER`, `MESSAGE`, `MENU_*`, `EVENT`, `FSM`, `DATABASE`, `USERFLAG` | Mission plumbing. |
| **Functional** | Self-contained behaviours: `DETECTION`, `MANTIS`, `SHORAD`, `SEAD`, `RAT`, `SCORING`, `RANGE`, `WAREHOUSE`, `ZONE_CAPTURE_COALITION` | Drop-in systems. |
| **Ops** | The modern high-level layer: `AUFTRAG` (missions), `FLIGHTGROUP`/`ARMYGROUP`/`NAVYGROUP`, `AIRWING`/`BRIGADE`/`FLEET`, `COMMANDER`, `CHIEF`, plus `CTLD`, `CSAR`, `AWACS`, `ATIS` | Whole campaign systems. |
| **Sound / Navigation / Shapes / Utilities** | `SRS`, `RADIO`, `BEACON`, geometry helpers, `UTILS` | Support. |

Working rule: **stay as high as the task allows**. If `AUFTRAG` expresses the mission, do not hand-build DCS task tables. If a `SET_GROUP` filter expresses "all live red ground groups", do not write the loop.

## Naming and idiom

- Classes are UPPERCASE globals: `GROUP`, `SPAWN`, `SET_UNIT`, `AUFTRAG`.
- Constructors: `CLASS:New(...)`, finders: `CLASS:FindByName(name)`.
- Methods are `:`-called and most return `self`, so they chain.
- Wrapper objects are **not** DCS objects. `GROUP:GetDCSObject()` unwraps when you need the raw API.
- A wrapper can outlive its DCS object: `:IsAlive()` before use, exactly as with the raw API.

```lua
local grp = GROUP:FindByName("CAP 1")
if grp and grp:IsAlive() then
  grp:OptionROEOpenFire()
end
```

## The five things you actually use constantly

```lua
-- 1. SPAWN — respawn a Mission Editor template, as many times as you like
local sp = SPAWN:New("Bomber Template")
  :InitLimit(8, 0)            -- max 8 alive, 0 = unlimited total
  :InitRandomizeZones({ ZONE:New("Ingress") })
  :OnSpawnGroup(function(grp) grp:OptionROEReturnFire() end)
  :SpawnScheduled(300, 0.5)   -- every 300 s ±50 %

-- 2. SET_* — a live, self-updating collection
local reds = SET_GROUP:New()
  :FilterCoalitions("red"):FilterCategoryGround():FilterStart()
reds:ForEachGroupAlive(function(g) ... end)

-- 3. ZONE — named ME zone, or built in script
local z = ZONE:New("TARGET")
if grp:IsCompletelyInZone(z) then ... end

-- 4. SCHEDULER — repeating work
SCHEDULER:New(nil, function() ... end, {}, 10, 30)   -- start +10 s, repeat 30 s

-- 5. MESSAGE / MENU
MESSAGE:New("Bombers inbound", 20):ToCoalition(coalition.side.RED)
MENU_COALITION_COMMAND:New(coalition.side.RED, "Report", parentMenu, handlerFn)
```

## Hard-won rules

1. **`InitLimit` on every scheduled SPAWN.** Without it a repeating spawn will eventually fill the mission with groups and stall the server.
2. **`FilterStart()` is what makes a SET live.** A set built without it is empty or frozen. `FilterOnce()` is the deliberate snapshot alternative.
3. **Sets are event-driven, not polled** — a group spawned after `FilterStart()` joins automatically if it matches. That is the point of them.
4. **`SpawnScheduled` keeps running after the group dies.** Use `:InitCleanUp()` for stuck/damaged aircraft, and stop schedulers you no longer need (`:SpawnScheduleStop()`).
5. **MOOSE templates are late-activated ME groups.** `SPAWN:New("X")` needs a group literally named `X` in the mission, normally late-activated so it never appears on its own.
6. **Do not `:Destroy()` a template.** Destroy spawned instances.
7. **Coordinates**: `COORDINATE` is the MOOSE currency, not `Vec2`/`Vec3`. Convert at the boundary with `:GetVec2()`/`:GetVec3()`, and prefer `COORDINATE:Translate()`/`:GetBearingTo()` over hand-rolled trig.
8. **Wrap engine-called callbacks in `pcall`** exactly as with the raw API — `OnSpawnGroup`, event handlers, menu commands and scheduler bodies are all entry points where an error is silently swallowed or kills the handler.

## Debugging

```lua
BASE:TraceOnOff(true)
BASE:TraceClass("SPAWN")     -- or TraceLevel(3) / TraceAll(true)
self:E({ msg = "state", value = x })   -- error-level trace
self:I("info")  self:F("function entry")
```

Traces land in `dcs.log`. `BASE:TraceAll(true)` is enormous — scope it to a class.

`_MOOSEVERSION` tells you which build is loaded; report it when comparing against docs, since the online docs track `master`.

## Reference files

- **references/core.md** — SPAWN, SET_*, ZONE, COORDINATE, SCHEDULER, MESSAGE, MENU, EVENT, FSM, DATABASE, USERFLAG.
- **references/wrapper.md** — GROUP, UNIT, CLIENT, AIRBASE, STATIC: state queries, tasking, options, routing.
- **references/ops.md** — the Ops layer (AUFTRAG, OpsGroups, AIRWING/CHIEF) and the Functional modules, with guidance on which to reach for.

These are high-level maps with the method names that matter, not full signatures. For exact arguments, open the class page on the docs site.
