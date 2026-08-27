--[[
  Self-check for normandy_bomber_intercept.lua.

  Stubs enough of the DCS Mission Scripting Environment to load the mission
  script outside DCS and exercise the logic that does not need a running
  simulation: geometry from the trigger zones, player-count scaling, the
  intercept vector maths, kill accounting and wave resolution.

  Run:  lua test_normandy_bomber_intercept.lua
]]

-- DCS runs Lua 5.1 (LuaJIT), where math.atan2 exists. On a 5.3+ interpreter it
-- does not, so provide it here. This shim is test-only; the mission script is
-- correct as written for DCS.
if not math.atan2 then
  math.atan2 = function(y, x) return math.atan(y, x) end
end

-- --------------------------------------------------------------------------
-- Minimal DCS API stubs
-- --------------------------------------------------------------------------

local logLines = {}
local screenText = {}
local scheduled = {}
local now = 0

env = {
  info = function(m) logLines[#logLines + 1] = m end,
  warning = function(m) logLines[#logLines + 1] = m end,
  error = function(m) logLines[#logLines + 1] = "ERR " .. m end,
}

timer = {
  getTime = function() return now end,
  scheduleFunction = function(fn, arg, t)
    scheduled[#scheduled + 1] = { fn = fn, arg = arg, t = t }
    return #scheduled
  end,
  removeFunction = function() end,
}

coalition = {
  side = { NEUTRAL = 0, RED = 1, BLUE = 2 },
  getPlayers = function() return _G.TEST_PLAYERS or {} end,
  addGroup = function(_, _, data) return _G.TEST_MAKE_GROUP(data) end,
}

country = { id = { USA = 2, GERMANY = 6 } }

Group = {
  Category = { AIRPLANE = 0, HELICOPTER = 1, GROUND = 2, SHIP = 3 },
  getByName = function(name) return _G.TEST_GROUPS[name] end,
}

AI = {
  Task = { WeaponExpend = { ALL = "All" } },
  Option = {
    Air = {
      id = { ROE = 0, REACTION_ON_THREAT = 1, RTB_ON_BINGO = 6 },
      val = {
        ROE = { OPEN_FIRE_WEAPON_FREE = 1, RETURN_FIRE = 3 },
        REACTION_ON_THREAT = { NO_REACTION = 0, EVADE_FIRE = 2 },
      },
    },
  },
}

world = {
  event = { S_EVENT_DEAD = 8, S_EVENT_CRASH = 5, S_EVENT_UNIT_LOST = 30 },
  addEventHandler = function(h) _G.TEST_HANDLER = h end,
}

local zones = {
  BOMBER_INGRESS = { point = { x = 0, y = 0, z = 0 }, radius = 5000 },
  BOMBER_TARGET  = { point = { x = 80000, y = 0, z = 0 }, radius = 3000 },
}

trigger = {
  misc = { getZone = function(n) return zones[n] end },
  action = {
    outText = function(t) screenText[#screenText + 1] = t end,
    outTextForCoalition = function(_, t) screenText[#screenText + 1] = t end,
    outTextForGroup = function(_, t) screenText[#screenText + 1] = t end,
    setUserFlag = function(n, v) _G.TEST_FLAGS[n] = v end,
  },
}

missionCommands = {
  addSubMenuForCoalition = function() return { "root" } end,
  addCommandForCoalition = function() return { "cmd" } end,
}

-- --------------------------------------------------------------------------
-- Fake groups/units
-- --------------------------------------------------------------------------

_G.TEST_GROUPS = {}
_G.TEST_FLAGS = {}
_G.TEST_PLAYERS = {}

local function makeUnit(name, x, y, z, side)
  local alive = true
  local u
  u = {
    getName = function() return name end,
    isExist = function() return alive end,
    getPoint = function() return { x = x, y = y, z = z } end,
    getCoalition = function() return side or coalition.side.BLUE end,
    getGroup = function() return u.group end,
    kill = function() alive = false end,
    moveTo = function(nx, nz) x, z = nx, nz end,
  }
  return u
end

_G.TEST_MAKE_GROUP = function(data)
  local units = {}
  for i, ud in ipairs(data.units) do
    units[i] = makeUnit(ud.name, ud.x, ud.alt, ud.y)
  end
  local exists = true
  local g
  g = {
    getName = function() return data.name end,
    isExist = function() return exists end,
    getID = function() return 1 end,
    getUnits = function()
      local live = {}
      for _, u in ipairs(units) do
        if u.isExist() then live[#live + 1] = u end
      end
      return live
    end,
    getController = function()
      return { setOption = function() end, setTask = function() end }
    end,
    destroy = function() exists = false end,
    units = units,
  }
  for _, u in ipairs(units) do u.group = g end
  _G.TEST_GROUPS[data.name] = g
  return g
end

-- --------------------------------------------------------------------------
-- Harness
-- --------------------------------------------------------------------------

local function runDue()
  local i = 1
  while i <= #scheduled do
    local job = scheduled[i]
    if job.t and job.t <= now then
      local nextT = job.fn(job.arg, now)
      if nextT then job.t = nextT else job.t = nil end
    end
    i = i + 1
  end
end

local function advance(seconds)
  local step = 10
  for _ = 1, math.floor(seconds / step) do
    now = now + step
    runDue()
  end
end

local passed, failed = 0, 0
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
    print("  ok   " .. name)
  else
    failed = failed + 1
    print("  FAIL " .. name .. (detail and ("  -> " .. tostring(detail)) or ""))
  end
end

-- --------------------------------------------------------------------------
-- Load the mission script
-- --------------------------------------------------------------------------

local here = arg and arg[0] and arg[0]:match("^(.*)[/\\]") or "."
dofile(here .. "/normandy_bomber_intercept.lua")
local M = NBI

print("geometry")
local g = M.state.geom
check("ingress resolved", g.ingress.x == 0 and g.ingress.y == 0)
check("target resolved", g.target.x == 80000)
check("stream starts upwind of ingress",
      g.start.x == -M.cfg.ingressOffset, g.start.x)
check("egress is beyond the target",
      g.egress.x == 80000 + M.cfg.egressDistance, g.egress.x)

print("player scaling")
local function withPlayers(n)
  local t = {}
  for i = 1, n do t[i] = makeUnit("Player " .. i, 0, 3000, 0, coalition.side.RED) end
  _G.TEST_PLAYERS = t
  return t
end

withPlayers(0)
check("empty server clamps to 1", M.playerCount() == 1, M.playerCount())
withPlayers(1)
local _, b1, e1 = M.waveComposition(1)
check("solo wave 1: 3 bombers", b1 == 3, b1)
check("solo wave 1: no escort", e1 == 0, e1)
withPlayers(6)
local p6, b6, e6 = M.waveComposition(1)
check("six players clamp correctly", p6 == 6, p6)
check("six players scale bombers", b6 == 12, b6)
local _, _, e6w2 = M.waveComposition(2)
check("wave 2 brings escort", e6w2 == 3, e6w2)
local _, _, e6w3 = M.waveComposition(3)
check("wave 3 escort is heavier", e6w3 > e6w2, e6w3)
withPlayers(9)
check("more than six players clamps to 6", M.playerCount() == 6, M.playerCount())

print("wave lifecycle")
withPlayers(2)
M.state.nextWaveAt = now
advance(20)
check("wave 1 spawned", M.state.wave == 1, M.state.wave)
local bomberGroupName = next(M.state.bomberGroups)
check("bomber group tracked", bomberGroupName ~= nil)
local bombers = M.liveBombers()
check("bombers alive", #bombers == 5, #bombers)

local centre, count = M.streamCentre()
check("stream centre counted", count == 5, count)
check("stream centre near spawn", centre.x < 0, centre.x)

print("kill accounting")
bombers[1].kill()
M.handler:onEvent({ id = world.event.S_EVENT_DEAD, initiator = bombers[1] })
check("bomber kill counted", M.state.score.bombersDown == 1, M.state.score.bombersDown)

local ownLoss = makeUnit("Bf 109 K-4 Rotte 1", 0, 3000, 0, coalition.side.RED)
M.handler:onEvent({ id = world.event.S_EVENT_CRASH, initiator = ownLoss })
check("own loss counted", M.state.score.losses == 1, M.state.score.losses)
check("own loss is not a bomber kill", M.state.score.bombersDown == 1)

M.handler:onEvent({ id = world.event.S_EVENT_DEAD, initiator = nil })
check("nil initiator does not throw", true)

print("bomb run detection")
for _, u in ipairs(M.liveBombers()) do
  u.moveTo(g.target.x, g.target.y)
end
M.checkBombRuns()
check("bomb runs counted once per unit", M.state.score.bombed == 4, M.state.score.bombed)
M.checkBombRuns()
check("bomb runs are not double counted", M.state.score.bombed == 4, M.state.score.bombed)
check("all bombers done", M.allBombersDone())

print("resolution")
advance(M.cfg.waveGraceSeconds + M.cfg.tickSeconds * 2)
check("wave resolved", M.state.waveActive == false)
check("survivors counted as escaped", M.state.score.escaped == 4, M.state.score.escaped)
check("groups cleaned up", next(M.state.bomberGroups) == nil)
check("next wave scheduled", M.state.nextWaveAt ~= nil)

print("mission end")
M.state.wave = M.cfg.waves
M.finish()
check("completion flag set", _G.TEST_FLAGS.NBI_MISSION_COMPLETE == 1)
check("debrief printed", screenText[#screenText]:find("EINSATZ BEENDET") ~= nil)

print("errors")
local errs = 0
for _, l in ipairs(logLines) do
  if l:sub(1, 3) == "ERR" then
    errs = errs + 1
    print("  " .. l)
  end
end
check("no errors logged during the run", errs == 0, errs)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
