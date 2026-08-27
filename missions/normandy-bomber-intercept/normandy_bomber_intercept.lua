--[[
  Normandy Bomber Intercept — axis (Luftwaffe) scripted intercept mission
  Scales dynamically for 1..6 players. Difficulty: moderate.

  Entry point:  Mission Editor -> TRIGGERS -> ONCE / MISSION START -> DO SCRIPT FILE
  Requires:     two trigger zones, see README.md ("BOMBER_INGRESS", "BOMBER_TARGET")

  Pure DCS Mission Scripting Environment API. No MOOSE/MIST dependency.
  Lua 5.1 / LuaJIT.
]]

NBI = NBI or {}
local M = NBI

-- ---------------------------------------------------------------------------
-- Configuration — everything tunable lives here
-- ---------------------------------------------------------------------------

M.cfg = {
  -- Trigger zones placed in the Mission Editor.
  zoneIngress = "BOMBER_INGRESS",   -- where the bomber stream enters the map
  zoneTarget  = "BOMBER_TARGET",    -- what the bombers are coming to hit

  -- Coalitions. In DCS WW2 missions Germany is normally RED.
  playerSide = coalition.side.RED,
  enemySide  = coalition.side.BLUE,
  enemyCountry = country.id.USA,

  -- Unit type names. If a spawn fails, the log names the type — swap it here.
  -- "B-17G" and "P-51D" are WWII Assets Pack AI types.
  -- If you own the P-51 module and prefer it, use "P-51D-30-NA".
  bomberType = "B-17G",
  escortType = "P-51D",

  waves = 3,                    -- number of bomber waves
  waveGapSeconds = 180,         -- pause between a resolved wave and the next
  tickSeconds = 10,             -- main loop interval

  bomberAlt = 6000,             -- metres MSL
  bomberSpeed = 105,            -- m/s TAS (~205 kt)
  escortAltOffset = 600,        -- escort stacks above the bombers
  escortSpeed = 130,            -- m/s TAS

  bomberSkill = "Good",
  escortSkill = "Good",

  ingressOffset = 40000,        -- metres: stream starts this far upwind of the ingress zone
  egressDistance = 60000,       -- metres past the target before the wave despawns

  targetHitRadius = 2000,       -- a bomber inside this of the target counts as "bombed"
  waveGraceSeconds = 300,       -- hard timeout after the last bomber bombs or dies

  -- Player-count scaling. Player count is sampled when the wave spawns.
  bombersBase = 3,              -- bombers for 1 player
  bombersPerPlayer = 2,         -- extra bombers per additional player
  bombersMax = 12,
  escortsPerPlayer = 0.5,       -- moderate: thin escort
  escortDelaySeconds = 90,      -- moderate: escort arrives behind the stream
  escortsFirstWave = false,     -- wave 1 comes in unescorted
}

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

local function log(fmt, ...)
  env.info("[NBI] " .. string.format(fmt, ...))
end

local function logError(fmt, ...)
  env.error("[NBI] " .. string.format(fmt, ...))
end

-- Every engine-invoked entry point goes through this. An unhandled error in an
-- event handler or scheduled function disables it for the rest of the mission.
local function guard(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then logError("%s", tostring(err)) end
  return ok
end

local function vec2(v3) return { x = v3.x, y = v3.z } end

local function dist2(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

-- Unit bearing/range from a reference point, in the units aircrew actually use.
local function braa(fromVec3, toVec3)
  local dx = toVec3.x - fromVec3.x
  local dz = toVec3.z - fromVec3.z
  local brg = math.deg(math.atan2(dz, dx))
  if brg < 0 then brg = brg + 360 end
  local rng = math.sqrt(dx * dx + dz * dz)
  return brg, rng
end

local function metresToNm(m) return m / 1852 end
local function metresToFeet(m) return m * 3.28084 end

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

-- Point `dist` metres from `origin` along the heading `origin -> away from ref`.
local function extend(origin, direction, dist)
  local len = math.sqrt(direction.x * direction.x + direction.y * direction.y)
  if len == 0 then return { x = origin.x, y = origin.y } end
  return { x = origin.x + direction.x / len * dist,
           y = origin.y + direction.y / len * dist }
end

-- ---------------------------------------------------------------------------
-- Mission state
-- ---------------------------------------------------------------------------

M.state = {
  wave = 0,
  waveActive = false,
  waveResolveAt = nil,          -- model time the current wave is force-resolved
  nextWaveAt = nil,
  bomberGroups = {},            -- group name -> true
  escortGroups = {},
  bombedUnits = {},             -- unit name -> true (counted once)
  score = { bombersDown = 0, escortsDown = 0, bombed = 0, escaped = 0, losses = 0 },
  geom = nil,                   -- resolved once from the trigger zones
  spawnSeq = 0,
  finished = false,
}

-- ---------------------------------------------------------------------------
-- Geometry — derived from the two trigger zones, so nothing is map-specific
-- ---------------------------------------------------------------------------

function M.resolveGeometry()
  local zi = trigger.misc.getZone(M.cfg.zoneIngress)
  local zt = trigger.misc.getZone(M.cfg.zoneTarget)
  if not zi then
    error("trigger zone '" .. M.cfg.zoneIngress .. "' not found — see README.md")
  end
  if not zt then
    error("trigger zone '" .. M.cfg.zoneTarget .. "' not found — see README.md")
  end

  local ingress = vec2(zi.point)
  local target  = vec2(zt.point)
  local inbound = { x = target.x - ingress.x, y = target.y - ingress.y }
  local outbound = { x = -inbound.x, y = -inbound.y }

  M.state.geom = {
    ingress = ingress,
    target = target,
    -- Stream starts upwind of the ingress zone so players get an intercept run.
    start = extend(ingress, outbound, M.cfg.ingressOffset),
    egress = extend(target, inbound, M.cfg.egressDistance),
    targetVec3 = zt.point,
  }
  log("geometry resolved: ingress -> target = %.0f km",
      dist2(ingress, target) / 1000)
end

-- ---------------------------------------------------------------------------
-- Player scaling
-- ---------------------------------------------------------------------------

function M.playerCount()
  local players = coalition.getPlayers(M.cfg.playerSide) or {}
  local n = 0
  for _, u in pairs(players) do
    if u and u:isExist() then n = n + 1 end
  end
  return clamp(n, 1, 6)
end

function M.waveComposition(wave)
  local players = M.playerCount()
  local bombers = clamp(
    M.cfg.bombersBase + M.cfg.bombersPerPlayer * (players - 1),
    1, M.cfg.bombersMax)

  local escorts = 0
  if wave > 1 or M.cfg.escortsFirstWave then
    escorts = math.floor(players * M.cfg.escortsPerPlayer + 0.5)
    -- Later waves lean on the escort a little harder.
    if wave >= 3 then escorts = escorts + 1 end
  end

  return players, bombers, escorts
end

-- ---------------------------------------------------------------------------
-- Group construction (mission-file format tables)
-- ---------------------------------------------------------------------------

local function routePoint(p, alt, speed, task)
  return {
    type = "Turning Point",
    action = "Turning Point",
    x = p.x,
    y = p.y,
    alt = alt,
    alt_type = "BARO",
    speed = speed,
    speed_locked = true,
    ETA = 0,
    ETA_locked = false,
    formation_template = "",
    task = task or { id = "ComboTask", params = { tasks = {} } },
  }
end

local function makeUnits(typeName, count, origin, alt, speed, skill, heading, namePrefix)
  local units = {}
  for i = 1, count do
    -- Fan the flight out laterally so they do not spawn inside each other.
    local lateral = (i - 1) * 120
    units[i] = {
      type = typeName,
      name = namePrefix .. "-" .. i,
      x = origin.x + lateral,
      y = origin.y + lateral,
      alt = alt + (i - 1) * 30,
      alt_type = "BARO",
      speed = speed,
      skill = skill,
      heading = heading,
      payload = { fuel = "1000", flare = 0, chaff = 0, gun = 100, pylons = {} },
    }
  end
  return units
end

function M.spawnBombers(wave, count)
  local g = M.state.geom
  M.state.spawnSeq = M.state.spawnSeq + 1
  local name = string.format("NBI-Bombers-%d-%d", wave, M.state.spawnSeq)

  local heading = math.atan2(g.target.y - g.start.y, g.target.x - g.start.x)

  -- Bomb the target on arrival, then continue outbound and go home.
  local bombTask = {
    id = "ComboTask",
    params = { tasks = { [1] = {
      number = 1,
      auto = false,
      id = "Bombing",
      enabled = true,
      params = {
        point = g.target,
        attackQty = 1,
        expend = AI.Task.WeaponExpend.ALL,
        groupAttack = true,
        altitudeEnabled = false,
        directionEnabled = false,
      },
    } } },
  }

  local groupData = {
    name = name,
    task = "Ground Attack",
    visible = false,
    uncontrolled = false,
    hidden = false,
    x = g.start.x,
    y = g.start.y,
    units = makeUnits(M.cfg.bomberType, count, g.start, M.cfg.bomberAlt,
                      M.cfg.bomberSpeed, M.cfg.bomberSkill, heading, name),
    route = { points = {
      [1] = routePoint(g.start,   M.cfg.bomberAlt, M.cfg.bomberSpeed),
      [2] = routePoint(g.ingress, M.cfg.bomberAlt, M.cfg.bomberSpeed),
      [3] = routePoint(g.target,  M.cfg.bomberAlt, M.cfg.bomberSpeed, bombTask),
      [4] = routePoint(g.egress,  M.cfg.bomberAlt, M.cfg.bomberSpeed),
    } },
  }

  local group = coalition.addGroup(M.cfg.enemyCountry, Group.Category.AIRPLANE, groupData)
  if not group then
    logError("bomber spawn failed — check unit type '%s'", M.cfg.bomberType)
    return nil
  end

  -- Bombers defend themselves but do not go hunting.
  local ctl = group:getController()
  ctl:setOption(AI.Option.Air.id.ROE, AI.Option.Air.val.ROE.RETURN_FIRE)
  ctl:setOption(AI.Option.Air.id.REACTION_ON_THREAT,
                AI.Option.Air.val.REACTION_ON_THREAT.NO_REACTION)
  ctl:setOption(AI.Option.Air.id.RTB_ON_BINGO, false)

  M.state.bomberGroups[name] = true
  log("wave %d: spawned %d x %s as %s", wave, count, M.cfg.bomberType, name)
  return group
end

function M.spawnEscort(wave, count)
  if count <= 0 then return nil end
  local g = M.state.geom
  M.state.spawnSeq = M.state.spawnSeq + 1
  local name = string.format("NBI-Escort-%d-%d", wave, M.state.spawnSeq)

  local heading = math.atan2(g.target.y - g.start.y, g.target.x - g.start.x)
  local alt = M.cfg.bomberAlt + M.cfg.escortAltOffset

  -- Escort enters behind the stream and sweeps forward along its track.
  local behind = extend(g.start,
                        { x = g.start.x - g.ingress.x, y = g.start.y - g.ingress.y },
                        15000)

  local sweep = {
    id = "ComboTask",
    params = { tasks = { [1] = {
      number = 1,
      auto = false,
      id = "EngageTargets",
      enabled = true,
      params = {
        maxDist = 40000,
        targetTypes = { "Fighters" },
        priority = 0,
      },
    } } },
  }

  local groupData = {
    name = name,
    task = "CAP",
    visible = false,
    uncontrolled = false,
    hidden = false,
    x = behind.x,
    y = behind.y,
    units = makeUnits(M.cfg.escortType, count, behind, alt,
                      M.cfg.escortSpeed, M.cfg.escortSkill, heading, name),
    route = { points = {
      [1] = routePoint(behind,    alt, M.cfg.escortSpeed, sweep),
      [2] = routePoint(g.ingress, alt, M.cfg.escortSpeed),
      [3] = routePoint(g.target,  alt, M.cfg.escortSpeed),
      [4] = routePoint(g.egress,  alt, M.cfg.escortSpeed),
    } },
  }

  local group = coalition.addGroup(M.cfg.enemyCountry, Group.Category.AIRPLANE, groupData)
  if not group then
    logError("escort spawn failed — check unit type '%s'", M.cfg.escortType)
    return nil
  end

  local ctl = group:getController()
  ctl:setOption(AI.Option.Air.id.ROE, AI.Option.Air.val.ROE.OPEN_FIRE_WEAPON_FREE)
  ctl:setOption(AI.Option.Air.id.REACTION_ON_THREAT,
                AI.Option.Air.val.REACTION_ON_THREAT.EVADE_FIRE)

  M.state.escortGroups[name] = true
  log("wave %d: spawned %d x %s as %s", wave, count, M.cfg.escortType, name)
  return group
end

-- ---------------------------------------------------------------------------
-- Wave control
-- ---------------------------------------------------------------------------

function M.startWave()
  local s = M.state
  s.wave = s.wave + 1
  local players, bombers, escorts = M.waveComposition(s.wave)

  s.waveActive = true
  s.waveResolveAt = nil
  s.nextWaveAt = nil

  M.spawnBombers(s.wave, bombers)
  if escorts > 0 then
    timer.scheduleFunction(function(arg, time)
      guard(M.spawnEscort, arg.wave, arg.count)
      return nil
    end, { wave = s.wave, count = escorts }, timer.getTime() + M.cfg.escortDelaySeconds)
  end

  local msg = string.format(
    "*** ALARMSTART — Welle %d von %d ***\n%d Bomber im Anflug, Hoehe %d m.\n%s\nSpieler erfasst: %d",
    s.wave, M.cfg.waves, bombers, M.cfg.bomberAlt,
    escorts > 0 and ("Jagdschutz gemeldet: " .. escorts .. " Begleitjaeger.")
                 or "Kein Jagdschutz gemeldet.",
    players)
  trigger.action.outTextForCoalition(M.cfg.playerSide, msg, 25)
  log("wave %d started: %d players, %d bombers, %d escorts", s.wave, players, bombers, escorts)
end

-- Living units of every tracked group of one kind.
local function liveUnits(groupNames)
  local out = {}
  for name in pairs(groupNames) do
    local g = Group.getByName(name)
    if g and g:isExist() then
      for _, u in pairs(g:getUnits()) do
        if u and u:isExist() then out[#out + 1] = u end
      end
    end
  end
  return out
end

function M.liveBombers() return liveUnits(M.state.bomberGroups) end
function M.liveEscorts() return liveUnits(M.state.escortGroups) end

-- The centroid of the stream, used for the intercept vector call.
function M.streamCentre()
  local units = M.liveBombers()
  if #units == 0 then return nil, 0 end
  local sx, sy, sz = 0, 0, 0
  for _, u in ipairs(units) do
    local p = u:getPoint()
    sx, sy, sz = sx + p.x, sy + p.y, sz + p.z
  end
  local n = #units
  return { x = sx / n, y = sy / n, z = sz / n }, n
end

function M.checkBombRuns()
  local s = M.state
  local target = { x = s.geom.target.x, y = s.geom.target.y }
  for _, u in ipairs(M.liveBombers()) do
    local name = u:getName()
    if not s.bombedUnits[name] then
      local p = u:getPoint()
      if dist2({ x = p.x, y = p.z }, target) <= M.cfg.targetHitRadius then
        s.bombedUnits[name] = true
        s.score.bombed = s.score.bombed + 1
        trigger.action.outTextForCoalition(M.cfg.playerSide,
          "Bombenabwurf ueber dem Ziel! Ein Bomber ist durchgekommen.", 10)
      end
    end
  end
end

function M.resolveWave()
  local s = M.state
  s.waveActive = false

  -- Anything still alive got away.
  local escaped = #M.liveBombers()
  s.score.escaped = s.score.escaped + escaped

  for name in pairs(s.bomberGroups) do
    local g = Group.getByName(name)
    if g and g:isExist() then g:destroy() end
  end
  for name in pairs(s.escortGroups) do
    local g = Group.getByName(name)
    if g and g:isExist() then g:destroy() end
  end
  s.bomberGroups = {}
  s.escortGroups = {}

  trigger.action.outTextForCoalition(M.cfg.playerSide, string.format(
    "Welle %d beendet.\nAbschuesse gesamt: %d Bomber, %d Jaeger.\nDurchgekommen: %d, entkommen: %d.",
    s.wave, s.score.bombersDown, s.score.escortsDown, s.score.bombed, s.score.escaped), 20)
  log("wave %d resolved", s.wave)

  if s.wave >= M.cfg.waves then
    M.finish()
  else
    s.nextWaveAt = timer.getTime() + M.cfg.waveGapSeconds
    trigger.action.outTextForCoalition(M.cfg.playerSide, string.format(
      "Naechste Welle in %d Minuten. Landen, auftanken, aufmunitionieren.",
      math.floor(M.cfg.waveGapSeconds / 60)), 15)
  end
end

function M.finish()
  local s = M.state
  s.finished = true
  local total = s.score.bombed + s.score.escaped + s.score.bombersDown
  local pct = total > 0 and math.floor(s.score.bombersDown / total * 100) or 0

  local verdict
  if s.score.bombed == 0 then
    verdict = "Der Angriff wurde vollstaendig abgewehrt. Hervorragend."
  elseif pct >= 60 then
    verdict = "Schwere Verluste beim Feind. Der Angriff wurde weitgehend gebrochen."
  elseif pct >= 30 then
    verdict = "Teilerfolg. Ein Teil der Bomberstroeme hat das Ziel erreicht."
  else
    verdict = "Der Angriff ist durchgekommen. Das Ziel wurde getroffen."
  end

  trigger.action.outTextForCoalition(M.cfg.playerSide, string.format(
    "*** EINSATZ BEENDET ***\n\nBomber abgeschossen: %d (%d%%)\nJaeger abgeschossen: %d\n" ..
    "Bomber ueber dem Ziel: %d\nEntkommen: %d\nEigene Verluste: %d\n\n%s",
    s.score.bombersDown, pct, s.score.escortsDown,
    s.score.bombed, s.score.escaped, s.score.losses, verdict), 60)

  trigger.action.setUserFlag("NBI_MISSION_COMPLETE", 1)
  log("mission complete: %d bombers down, %d bombed, %d escaped, %d losses",
      s.score.bombersDown, s.score.bombed, s.score.escaped, s.score.losses)
end

-- ---------------------------------------------------------------------------
-- Main loop
-- ---------------------------------------------------------------------------

function M.tick()
  local s = M.state
  if s.finished then return end

  if s.waveActive then
    M.checkBombRuns()

    local live = #M.liveBombers()
    if live == 0 then
      M.resolveWave()
      return
    end

    -- Every surviving bomber has already bombed: start the egress countdown.
    if s.waveResolveAt == nil and M.allBombersDone() then
      s.waveResolveAt = timer.getTime() + M.cfg.waveGraceSeconds
    end
    if s.waveResolveAt and timer.getTime() >= s.waveResolveAt then
      M.resolveWave()
    end
  elseif s.nextWaveAt and timer.getTime() >= s.nextWaveAt then
    M.startWave()
  end
end

-- How many of the currently living bombers have already dropped.
function M.countBombed()
  local n = 0
  for _, u in ipairs(M.liveBombers()) do
    if M.state.bombedUnits[u:getName()] then n = n + 1 end
  end
  return n
end

function M.allBombersDone()
  local units = M.liveBombers()
  if #units == 0 then return true end
  for _, u in ipairs(units) do
    if not M.state.bombedUnits[u:getName()] then return false end
  end
  return true
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------

M.handler = {}

function M.handler:onEvent(event)
  guard(function()
    if not event then return end
    if event.id ~= world.event.S_EVENT_DEAD
       and event.id ~= world.event.S_EVENT_CRASH
       and event.id ~= world.event.S_EVENT_UNIT_LOST then
      return
    end

    local u = event.initiator
    if not u then return end

    local name
    local ok = pcall(function() name = u:getName() end)
    if not ok or not name then return end

    if string.find(name, "^NBI%-Bombers%-") then
      M.state.score.bombersDown = M.state.score.bombersDown + 1
      trigger.action.outTextForCoalition(M.cfg.playerSide,
        "Bomber abgeschossen! (" .. M.state.score.bombersDown .. ")", 8)
    elseif string.find(name, "^NBI%-Escort%-") then
      M.state.score.escortsDown = M.state.score.escortsDown + 1
      trigger.action.outTextForCoalition(M.cfg.playerSide,
        "Begleitjaeger abgeschossen! (" .. M.state.score.escortsDown .. ")", 8)
    else
      -- A player loss only counts if it was one of ours.
      local sideOk = pcall(function() return u:getCoalition() end)
      if sideOk and u:getCoalition() == M.cfg.playerSide then
        M.state.score.losses = M.state.score.losses + 1
      end
    end
  end)
end

-- ---------------------------------------------------------------------------
-- F10 radio menu
-- ---------------------------------------------------------------------------

function M.reportStream()
  local centre, count = M.streamCentre()
  if not centre then
    trigger.action.outTextForCoalition(M.cfg.playerSide,
      "Funkmeldung: derzeit keine Bomber im Anflug.", 10)
    return
  end

  -- Bearing/range from each player's own aircraft, plus a common reference.
  local players = coalition.getPlayers(M.cfg.playerSide) or {}
  local reported = false
  for _, u in pairs(players) do
    if u and u:isExist() then
      local g = u:getGroup()
      if g and g:isExist() then
        local brg, rng = braa(u:getPoint(), centre)
        trigger.action.outTextForGroup(g:getID(), string.format(
          "Jaegerleitstelle: Dicke Autos, Peilung %03d, Entfernung %.0f km (%.0f nm), Hoehe %.0f m (%.0f ft), %d Maschinen.",
          brg, rng / 1000, metresToNm(rng), centre.y, metresToFeet(centre.y), count), 20)
        reported = true
      end
    end
  end

  if not reported then
    trigger.action.outTextForCoalition(M.cfg.playerSide, string.format(
      "Jaegerleitstelle: %d Bomber, Hoehe %.0f m.", count, centre.y), 15)
  end
end

function M.markStream()
  local centre, count = M.streamCentre()
  if not centre then
    trigger.action.outTextForCoalition(M.cfg.playerSide,
      "Keine Bomber zu markieren.", 10)
    return
  end
  if trigger.action.markToCoalition then
    M.state.markId = (M.state.markId or 9000) + 1
    trigger.action.markToCoalition(M.state.markId,
      "Bomberstrom (" .. count .. ")", centre, M.cfg.playerSide, false)
    trigger.action.outTextForCoalition(M.cfg.playerSide,
      "Position auf der F10-Karte markiert.", 10)
  else
    M.reportStream()
  end
end

function M.reportStatus()
  local s = M.state
  local players = M.playerCount()
  trigger.action.outTextForCoalition(M.cfg.playerSide, string.format(
    "Lage:\nWelle %d von %d%s\nSpieler: %d\nAbschuesse: %d Bomber, %d Jaeger\n" ..
    "Durchgekommen: %d   Eigene Verluste: %d",
    s.wave, M.cfg.waves, s.waveActive and " (laufend)" or "",
    players, s.score.bombersDown, s.score.escortsDown, s.score.bombed, s.score.losses), 20)
end

function M.forceNextWave()
  local s = M.state
  if s.finished then
    trigger.action.outTextForCoalition(M.cfg.playerSide, "Einsatz ist beendet.", 10)
    return
  end
  if s.waveActive then
    trigger.action.outTextForCoalition(M.cfg.playerSide,
      "Es ist noch eine Welle in der Luft.", 10)
    return
  end
  s.nextWaveAt = timer.getTime()
  trigger.action.outTextForCoalition(M.cfg.playerSide,
    "Naechste Welle wird vorgezogen.", 10)
end

function M.buildMenu()
  local root = missionCommands.addSubMenuForCoalition(M.cfg.playerSide, "Jaegerleitstelle")
  missionCommands.addCommandForCoalition(M.cfg.playerSide, "Bomberstrom melden", root,
    function() guard(M.reportStream) end, nil)
  missionCommands.addCommandForCoalition(M.cfg.playerSide, "Bomberstrom auf Karte markieren", root,
    function() guard(M.markStream) end, nil)
  missionCommands.addCommandForCoalition(M.cfg.playerSide, "Lage", root,
    function() guard(M.reportStatus) end, nil)
  missionCommands.addCommandForCoalition(M.cfg.playerSide, "Naechste Welle sofort", root,
    function() guard(M.forceNextWave) end, nil)
end

-- ---------------------------------------------------------------------------
-- Start-up
-- ---------------------------------------------------------------------------

function M.start()
  M.resolveGeometry()
  M.buildMenu()
  world.addEventHandler(M.handler)

  timer.scheduleFunction(function(_, time)
    guard(M.tick)
    return time + M.cfg.tickSeconds
  end, nil, timer.getTime() + M.cfg.tickSeconds)

  -- Let players get airborne before the first wave.
  M.state.nextWaveAt = timer.getTime() + 120

  trigger.action.outTextForCoalition(M.cfg.playerSide,
    "Jagdgeschwader — Bereitschaft.\nFeindliche Bomberverbaende werden erwartet.\n" ..
    "Erste Welle in etwa 2 Minuten. Funkmenue: F10 -> Jaegerleitstelle.", 30)
  log("started")
end

if not guard(M.start) then
  trigger.action.outText("[NBI] Startfehler — siehe dcs.log", 60)
end
