# DCS Scripting Patterns and Pitfalls

Idioms that keep mission scripts from breaking in the ways DCS scripts usually break.

## Namespace everything

One Lua state per mission, shared by every `DO SCRIPT`, init script and AI `Script` action. Unqualified globals collide with other scripts, MOOSE, MIST and whatever the server owner loaded.

```lua
MyMission = MyMission or {}
local M = MyMission
M.state = M.state or {}
```

## Safe event handler

An uncaught error inside `onEvent` can kill the handler for the rest of the mission.

```lua
M.handler = {}
function M.handler:onEvent(event)
  local ok, err = pcall(function()
    if event.id == world.event.S_EVENT_DEAD then
      local u = event.initiator
      if u and u:isExist() then
        env.info("dead: " .. u:getName())
      end
    end
  end)
  if not ok then env.error("MyMission event handler: " .. tostring(err)) end
end
world.addEventHandler(M.handler)
```

Rules: nil-check `initiator`, `target`, `weapon` and `place` every time — which fields are populated depends on the event. Getting a name from a dead object can fail, so guard with `isExist()`.

## Periodic loop

```lua
local function step(arg, time)
  local ok, err = pcall(M.tick, arg)
  if not ok then
    env.error("MyMission tick: " .. tostring(err))
  end
  return time + 10          -- nil would end the loop permanently
end
M.loopId = timer.scheduleFunction(step, nil, timer.getTime() + 10)
```

Returning nothing is the same as returning `nil` — the loop silently stops. Always return an explicit time. Stop with `timer.removeFunction(M.loopId)`.

## Zone occupancy check

`trigger.misc.getZone` gives a `{ point = Vec3, radius = Distance }` circle. There is no built-in "is unit in zone", so:

```lua
local function inZone(unit, zoneName)
  local z = trigger.misc.getZone(zoneName)
  if not (z and unit and unit:isExist()) then return false end
  local p = unit:getPoint()
  local dx, dz = p.x - z.point.x, p.z - z.point.z
  return (dx * dx + dz * dz) <= (z.radius * z.radius)   -- 2D; ignore altitude
end
```

Compare squared distances; skip `math.sqrt`. Decide deliberately whether altitude counts — for most ground zones it must not.

## Iterating a coalition without leaking dead handles

```lua
for _, group in pairs(coalition.getGroups(coalition.side.RED, Group.Category.GROUND)) do
  if group:isExist() then
    for _, unit in pairs(group:getUnits()) do   -- getUnits() already excludes dead units
      ...
    end
  end
end
```

`Group:getSize()` is the **initial** size and never shrinks; use `#group:getUnits()` for survivors.

## Radio menu (F10 Other)

```lua
local root = missionCommands.addSubMenuForCoalition(coalition.side.BLUE, "Support")
missionCommands.addCommandForCoalition(coalition.side.BLUE, "Request CAS", root,
  function(arg) M.spawnCas(arg) end, { flight = 1 })
```

Store the returned `Path` if you intend to remove or nest under it — a `Path` is opaque and must never be constructed by hand. Menu callbacks run in the mission's Lua state; wrap the body in `pcall` for the same reason as event handlers. Group menus are addressed by `Group:getID()`, not by name.

## Spawning from a Mission Editor template

`coalition.addGroup` requires the full mission-file group table. Do not hand-write it. Extract the group from the `.miz` (`mission` file inside the zip) and template it:

```lua
function M.spawn(name, template, country, cat)
  local g = mist and mist.utils.deepCopy(template) or M.deepCopy(template)
  g.name = name
  for i, u in ipairs(g.units) do
    u.name = name .. "-" .. i
    u.unitId = nil                -- let the sim assign
  end
  g.groupId = nil
  return coalition.addGroup(country, cat, g)
end
```

Clearing `groupId` / `unitId` avoids stealing another group's mission ID. Reusing an existing **name** destroys the existing group — a legitimate respawn technique, but never accidental.

## Vec2/Vec3 confusion

The single most common bug. `Vec2.y` is a **north-east plane** coordinate that maps to `Vec3.z`, not to altitude.

```lua
-- WRONG: treats altitude as easting
local v2 = { x = p.x, y = p.y }
-- RIGHT
local v2 = { x = p.x, y = p.z }
```

Task params take `Vec2` (`point`, waypoint `x`/`y`); object getters return `Vec3`. Convert at the boundary.

## Sanitisation

`MissionScripting.lua` removes `io`, `lfs`, `os` and restricts `require` in the MSE. A script relying on file I/O only runs on a server that de-sanitised — state that requirement explicitly rather than shipping code that silently fails. `env.info` to `dcs.log` is the supported way to get data out.

## Debugging

```lua
env.info("MyMission: " .. tostring(value))   -- Saved Games/DCS/Logs/dcs.log
trigger.action.outText("debug: " .. tostring(value), 10)  -- on-screen, all players
```

Never enable `showMessageBox` or `env.setErrorMessageBoxEnabled(true)` on a server — it blocks the sim behind a modal.

A serialiser is worth having once:

```lua
function M.dump(t, indent)
  indent = indent or ""
  if type(t) ~= "table" then return tostring(t) end
  local out = "{\n"
  for k, v in pairs(t) do
    out = out .. indent .. "  [" .. tostring(k) .. "] = " .. M.dump(v, indent .. "  ") .. ",\n"
  end
  return out .. indent .. "}"
end
```

## Persistence

```lua
-- init part of the script: read what the previous run saved
local saved = world.getPersistenceData("MyMission") or {}

-- register once: called by the sim whenever state is saved
world.setPersistenceHandler("MyMission", function()
  return { captured = M.state.captured }   -- must be JSON-serialisable
end)
```

`getPersistenceData` always returns the value as of mission start, even after an in-mission save — that is deliberate, so saving cannot perturb the sim. Names share one namespace across all scripts and frameworks: prefix distinctively.

## Ordering

The init script runs before the first unit spawns and before the first trigger action. Anything reaching for `Unit.getByName` at init time will find non-activated units (fine) but not late-activated or script-spawned ones. Defer such lookups into a scheduled function or an `S_EVENT_BIRTH` handler.

`S_EVENT_MISSION_START` fires before mission scripts load and can never be observed from one — use the top level of the init script as your "mission start".

## Pitfall checklist

| Symptom | Cause |
|---|---|
| Script stops working silently mid-mission | Unhandled error in an event handler or scheduled function; no `pcall` |
| Scheduled function ran exactly once | Handler returned `nil`/nothing instead of the next model time |
| `attempt to index a nil value` on `event.initiator` | Field not populated for that event id |
| Group "not dead" although all units gone | Bot ditched — handle `S_EVENT_EMERGENCY_LANDING` |
| Object destroyed but cleanup never ran | `Object:destroy()` fires no event, unlike combat death |
| Ground unit ignores `setTask` on the unit | Ground/naval units have no unit controller — use the group's |
| Task sends aircraft to the wrong place | `Vec2.y` used as altitude instead of easting |
| Spawned group replaced an existing one | Name collision — the old group is destroyed and its mission ID taken |
| `setOnOff` does nothing | Works only for ground and naval groups |
| Enum comparison fails after a patch | Hardcoded numeric enum value instead of the named constant |
