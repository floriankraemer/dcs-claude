# Normandy Bomber Intercept

An axis (Luftwaffe) bomber-interception mission for the DCS Normandy map, scaling dynamically for 1–6 players.

The Mission Editor part is deliberately tiny: six client slots, two trigger zones, one trigger.
Everything else — bomber waves, escort, scaling to the live player count, the fighter-control radio menu, scoring and the debrief — happens at runtime in `normandy_bomber_intercept.lua`.

Player-count scaling has to happen at runtime, because the Mission Editor cannot know how many people will actually be in the server.
Each wave samples the live player count at the moment it spawns, so someone joining between waves changes the next wave.

## What the mission does

Allied bomber streams cross the Channel toward a target inland.
Players scramble, get vectored onto the stream by fighter control, and try to break up the raid before it reaches the target.

- **3 waves** by default, with a rest period between them for landing, rearming and refuelling.
- **Wave 1 comes in unescorted.** Waves 2 and 3 bring a Mustang escort that arrives ~90 seconds behind the stream, so the first pass is on the bombers and the fight develops afterwards.
- Bombers fly a formation box at 6000 m, defend themselves with their gunners, and do **not** break formation to evade — attacking them is a gunnery problem, not a dogfight.
- Bombers that reach the target drop and count against you. Bombers that survive past the target escape.
- The mission ends after the last wave with a scored debrief.

Difficulty is set to **moderate**: gunners are live, escort is thin and delayed, AI skill is `Good`.

## Setup in the Mission Editor

### 1. New mission

- Map: **Normandy** (Normandy 2 works too).
- Era: WW2. Set the date somewhere in 1944 and the time to daylight — the intercept is a visual-acquisition problem and dawn/dusk makes it much harder.
- Weather: your choice. Broken cloud below 5000 m makes the intercept considerably harder; clear skies is the fair starting point.

### 2. Player slots

Place **six client aircraft** on a German-held airfield (Evreux, Beaumont-le-Roger, Saint-André-de-l'Eure or similar), coalition **RED / Germany**.

Suggested split so everyone can fly whatever they own:

| Slots | Type |
|---|---|
| 1–2 | Bf 109 K-4 |
| 3–4 | FW 190 A-8 |
| 5–6 | FW 190 D-9 |

Set skill to **Client** on all six (not Player) so they work in both single-player and multiplayer.
Slots for modules a player does not own simply show as unavailable — they do not break the mission.

Give them a sensible interceptor loadout and enough fuel for a climb to 6500 m plus a fight — roughly 60–75%.

### 3. Trigger zones

Place exactly two trigger zones. The script reads all of its geometry from these, so the mission works anywhere on the map without touching the code.

| Zone name | Where | Radius |
|---|---|---|
| `BOMBER_INGRESS` | Over the Channel or the coast, where the stream should cross in | 5000 m |
| `BOMBER_TARGET` | The inland target the bombers are attacking | 3000 m |

Names must match exactly, in capitals.

The stream spawns 40 km upwind of `BOMBER_INGRESS` on the line running from ingress to target, so put the ingress zone where you want the raid to *become visible*, not where it spawns.
Leave at least 60–80 km between the ingress zone and the target: that gap is the players' intercept window, and it is the main difficulty dial in the whole mission.

Put `BOMBER_TARGET` far enough from the player airfield that a scramble is a real climb — 40 km or more.

### 4. The trigger

**TRIGGERS → New Trigger**

- Type: `4 MISSION START` (or `1 ONCE` with condition `TIME MORE (1)`)
- Action: `DO SCRIPT FILE` → load `normandy_bomber_intercept.lua`

That is the entire wiring.

### 5. Optional polish

None of this is required, but it makes the mission feel finished:

- A few German flak batteries around `BOMBER_TARGET` — they add pressure on the bomb run and give you something to avoid when you follow the stream in.
- An `EWR` ground unit (Freya/Würzburg radar) on the coast, purely as set dressing; the script's fighter control does not depend on it.
- A briefing describing the scenario, and a note that fighter control lives under **F10 → Jägerleitstelle**.

## In-flight radio menu

**F10 → Jägerleitstelle**

| Item | Effect |
|---|---|
| Bomberstrom melden | Bearing, distance, altitude and count of the stream, measured from *your own aircraft* |
| Bomberstrom auf Karte markieren | Drops a marker on the F10 map at the stream's current position |
| Lage | Current wave, player count, running score |
| Nächste Welle sofort | Skips the rest period and launches the next wave immediately |

The vector call is per-aircraft, so each player gets a bearing from where they actually are.

## Tuning

Everything is in the `M.cfg` table at the top of the script.

| Setting | Effect |
|---|---|
| `waves` | Number of bomber waves (default 3) |
| `waveGapSeconds` | Rest period between waves (default 180) |
| `bombersBase` / `bombersPerPlayer` / `bombersMax` | Scaling curve: 3 bombers solo, +2 per extra player, capped at 12 |
| `escortsPerPlayer` | Escort density. `0.5` is moderate; `1.0` is hard |
| `escortsFirstWave` | Set `true` to escort wave 1 as well |
| `escortDelaySeconds` | How far behind the stream the escort arrives |
| `bomberSkill` / `escortSkill` | `"Average"`, `"Good"`, `"High"`, `"Excellent"` |
| `ingressOffset` | How far upwind of the ingress zone the stream spawns |
| `bomberAlt` | Stream altitude in metres. Raising it makes the intercept much harder |

To make it **harder**: `escortsPerPlayer = 1.0`, `escortsFirstWave = true`, `escortSkill = "High"`, `escortDelaySeconds = 0`.

To make it **easier**: `bomberSkill = "Average"`, `waves = 2`, raise `waveGapSeconds`.

### Unit types

```lua
bomberType = "B-17G",
escortType = "P-51D",
```

These are the WWII Assets Pack AI types.
If a spawn fails, the type name is the first thing to check — `dcs.log` will contain a line naming it. Swap in whatever your install has, for example `"P-51D-30-NA"` if you own the Mustang module and prefer it, or `"Ju-88A4"` for a different bomber.

## Verifying it works

1. Load the mission. Within a couple of seconds you should see the readiness message on screen.
2. Check `Saved Games/DCS/Logs/dcs.log` for lines starting with `[NBI]`. You want:
   ```
   [NBI] geometry resolved: ingress -> target = 85 km
   [NBI] started
   ```
   If instead you see `trigger zone 'BOMBER_INGRESS' not found`, the zone names do not match.
3. The first wave spawns after 2 minutes. `[NBI] wave 1 started: 1 players, 3 bombers, 0 escorts` confirms scaling worked.
4. **F10 → Jägerleitstelle → Bomberstrom melden** should give you a bearing and range.

If the mission fails to start, an on-screen message says so and the reason is in `dcs.log`.

## Running the self-check

`test_normandy_bomber_intercept.lua` stubs the DCS scripting API and exercises the logic that does not need a running simulation — geometry, player scaling, the intercept vector maths, kill accounting, bomb-run detection and wave resolution.

With a Lua interpreter installed:

```sh
cd missions/normandy-bomber-intercept
lua test_normandy_bomber_intercept.lua
```

Without one, any Lua runtime works — e.g. via Python's `lupa`:

```sh
pip install lupa
python3 -c "from lupa import LuaRuntime; LuaRuntime().execute(open('test_normandy_bomber_intercept.lua').read())"
```

Expected: `31 passed, 0 failed`.

The test cannot validate anything that needs DCS itself — that unit type names exist in your install, that the spawned route flies sensibly, or that the AI behaves. Those need one load of the mission.

## Known limits

- **Unit type names are install-dependent.** The script logs and continues rather than dying if a spawn fails, but the wave will be empty. Verified only against the type strings above.
- **The escort hunts fighters, not the bomber stream's attackers specifically.** It sweeps the stream's track with `EngageTargets` at 40 km, which behaves like an escort in practice but will chase a lone contact away from the bombers.
- **Bombers do not re-attack.** One pass at the target, then outbound. A wave that gets through is gone.
- **No respawn handling.** Players who die return via the normal DCS slot system; deaths count in the score, but nothing else changes.
