---
name: dcs-scripting-engine
description: DCS World (Eagle Dynamics Digital Combat Simulator) Mission Scripting Environment — the Lua API exposed to mission scripts. Covers singletons (env, timer, land, atmosphere, world, coalition, country, trigger, coord, radio, missionCommands, AI), the object classes (Object, CoalitionObject, Unit, Group, Weapon, Airbase, StaticObject, SceneryObject, Spot), event handling, coordinate systems, and spawning. Trigger on "DCS script", "mission script", "DO SCRIPT", "MOOSE/MIST", ".miz", "Unit.getByName", "coalition.addGroup", "world.addEventHandler", "timer.scheduleFunction", "trigger.action.*", or any DCS World mission scripting task. For AI tasks/commands/behaviour options see references/ai-tasking.md.
---

# DCS World Scripting Engine

Lua API the simulator exports into the **Mission Scripting Environment** (MSE). Source: DCS World Scripting Engine documentation (digitalcombatsimulator.com/en/support/faq/scripting_engine/).

## Where scripts run

| Entry point | Notes |
|---|---|
| Trigger action `DO SCRIPT` / `DO SCRIPT FILE` | Most common for mission-wide scripts. |
| Trigger condition `EXPRESSION` | Must return boolean or nil. |
| AI Tasking `Script` / `Script File` (waypoint action or triggered action) | Runs when the group reaches the waypoint, or when fired via `AI TASK`. |
| AI Tasking `CONDITION (LUA EXPRESSION)` | Stop/start condition. Return boolean or nil. |
| Mission init script / init script file | Runs **before** first unit spawn and before first trigger action. Script *or* script file, never both. |

All of these share **one** Lua state per mission. Globals leak between scripts — namespace your code in a single table.

## Non-negotiable rules

1. **Never operate on raw enum values.** Use `coalition.side.BLUE`, not `2`. Values are not part of the contract.
2. **The MSE is sandboxed.** No `io`, `lfs`, `os.execute`, `require` of arbitrary files unless the server operator de-sanitised `MissionScripting.lua`. Never write a script that *depends* on de-sanitisation without saying so explicitly.
3. **An error in a script silently kills the rest of that script.** Wrap risky entry points (event handlers, scheduled functions, radio menu callbacks) in `pcall` and log with `env.error`.
4. **Objects go stale.** A `Unit` handle survives the unit's death. Always `unit:isExist()` (or check `Unit.getByName` returns non-nil) before use.
5. **Everything is metric and radian.** Distance = metres, mass = kg, time = seconds, angle = radians.

## Coordinate system

Ground is an infinite plane. Axes: **x = north, z = east, y = up**.

```lua
Vec3 = { x = <north>, y = <alt MSL>, z = <east> }
Vec2 = { x = <north>, y = <east> }   -- NOTE: Vec2.y maps to Vec3.z
```

`Position3` = `{ p = Vec3, x = Vec3 (front), y = Vec3 (up), z = Vec3 (right) }` — a point plus a row-major orthonormal orientation matrix.

Converting Vec2 ↔ Vec3 is the single most common bug in DCS scripts. Write helpers once:

```lua
local function toVec3(v2, alt)
  return { x = v2.x, y = alt or land.getHeight(v2), z = v2.y }
end
local function toVec2(v3) return { x = v3.x, y = v3.z } end
```

Conversions to lat/long and MGRS live in `coord` (see references/singletons.md).

## Timing

```lua
timer.getTime()     -- model time (sim clock, pausable/accelerated), seconds
timer.getAbsTime()  -- mission time = model time + mission start time
timer.getTime0()    -- mission start time
```

Scheduling is the DCS main loop. A scheduled function **returns the model time of its next call**, or `nil` to stop:

```lua
local function tick(arg, time)
  -- work here
  return time + 5          -- re-arm 5 s later; return nil to stop
end
timer.scheduleFunction(tick, nil, timer.getTime() + 5)
```

`timer.setFunctionTime(id, t)` re-schedules; `timer.removeFunction(id)` cancels. Never busy-wait — there is no sleep, and a long-running script stalls the sim.

## Events

```lua
local handler = {}
function handler:onEvent(event)
  if event.id == world.event.S_EVENT_HIT then
    -- event.initiator, event.target, event.weapon, event.time, event.place
  end
end
world.addEventHandler(handler)
```

`world.removeEventHandler(handler)` takes the same table. Not every field is populated for every event — always nil-check `initiator`/`target`/`weapon`. `S_EVENT_MISSION_START` cannot be caught from a mission script (it fires before load). Full event list: references/singletons.md.

## Getting handles

```lua
Unit.getByName("Ford 1-1")        -- nil if destroyed; DOES see non-activated units
Group.getByName("Ford")
StaticObject.getByName("Depot")
Airbase.getByName("Batumi")
world.getPlayer()                 -- local player's unit (SP / server host)
coalition.getGroups(coalition.side.BLUE, Group.Category.AIRPLANE)
coalition.getPlayers(coalition.side.BLUE)
```

Group vs Unit control: **aircraft have per-unit controllers**; ground and naval units do **not** — only the group controller exists, so tasks apply to the whole group.

## Spawning

`coalition.addGroup(country.id.USA, Group.Category.AIRPLANE, groupData)` takes a table in **exactly the mission-file group format** (`name`, `task`, `units[]`, `route.points[]`, ...). Coalition comes from the country, never passed directly.

Reusing an existing group or unit name **destroys** the old one and steals its mission ID. Client-aircraft groups cannot be spawned. `coalition.addStaticObject(country, staticData)` is the static equivalent.

Because the format is verbose and undocumented in detail, the reliable workflow is: build the group once in the Mission Editor, extract its table from the `.miz` `mission` file, then template it in script.

## Quick task assignment

```lua
local ctl = Group.getByName("CAP 1"):getController()
ctl:setTask({ id = 'Orbit', params = { pattern = AI.Task.OrbitPattern.RACE_TRACK,
                                       point = {x = 0, y = 0}, altitude = 6000, speed = 180 } })
ctl:setOption(AI.Option.Air.id.ROE, AI.Option.Air.val.ROE.OPEN_FIRE)
```

Tasks, enroute tasks, commands, stop conditions and behaviour options: **references/ai-tasking.md**.

## Reference files

- **references/singletons.md** — env, timer, land, atmosphere, world (events, search, persistence, weather/fog), coalition, country, trigger, coord, radio, missionCommands, AI enums.
- **references/classes.md** — Object, CoalitionObject, Unit, Group, Weapon, Airbase, StaticObject, SceneryObject, Spot, Detection; descriptors and enums.
- **references/ai-tasking.md** — Controller: tasks, enroute tasks, special tasks (ControlledTask/ComboTask/WrappedAction), commands, behaviour options, formations, beacon and callsign tables.
- **references/patterns.md** — idioms: safe event handler, scheduler loop, zone polling, radio menus, debugging, common pitfalls.

Read the relevant reference before writing API calls — signatures and enum names are exact and easy to misremember.
