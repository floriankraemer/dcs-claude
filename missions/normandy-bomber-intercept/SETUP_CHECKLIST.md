# Manual Setup Checklist

Everything the script cannot do for itself. Work top to bottom; the whole thing is about 15 minutes in the Mission Editor.

Nothing here requires touching the Lua file.

---

## 1. Create the mission

- [ ] DCS → **MISSION EDITOR** → **New Mission**
- [ ] Map: **Normandy** (Normandy 2 also works)
- [ ] Coalition setup: Germany on **RED**, USA and UK on **BLUE**
      *(This is the WW2 default. If you flip it, change `playerSide` / `enemySide` / `enemyCountry` in `M.cfg`.)*
- [ ] Date: somewhere in **1944**
- [ ] Time: **10:00–14:00**
      *Daylight matters — the intercept is a visual acquisition problem, and low sun makes it far harder.*
- [ ] Weather: start with **clear or few clouds**
      *Cloud below 5000 m turns this into a very different, much harder mission. Add it once the mission works.*

## 2. Place the six player slots

On a German-held airfield — **Evreux**, **Beaumont-le-Roger**, or **Saint-André-de-l'Eure**.

- [ ] Country **Germany**, coalition **RED**, type **Aircraft**
- [ ] Create six client aircraft:

| Slot | Aircraft |
|---|---|
| 1–2 | Bf 109 K-4 |
| 3–4 | FW 190 A-8 |
| 5–6 | FW 190 D-9 |

- [ ] Skill on every slot: **Client**
      *Not "Player" — Client works in both single-player and multiplayer. "Player" only ever gives one usable slot.*
- [ ] Start type: **Takeoff from ramp** (cold) or **Takeoff from runway** (hot)
      *Hot start is recommended first time — a cold start eats most of the 2-minute pre-wave window.*
- [ ] Fuel: **60–75%** — enough for a climb to 6500 m plus a fight
- [ ] Loadout: default interceptor armament is fine
- [ ] Give the groups distinct names (they appear in the score as your losses)

Slots for modules you do not own show as unavailable and do not break anything.

## 3. Place the two trigger zones

This is the step the script depends on. Names must match **exactly**, in capitals.

- [ ] Zone **`BOMBER_INGRESS`** — over the Channel or on the coast, radius **5000**
- [ ] Zone **`BOMBER_TARGET`** — the inland target being raided, radius **3000**

Placement rules that decide how the mission plays:

- [ ] Leave **60–80 km** between the two zones
      *That gap is the players' intercept window. It is the single biggest difficulty dial in the mission — more distance is easier.*
- [ ] Keep `BOMBER_TARGET` at least **40 km** from the player airfield
      *So the scramble is a real climb rather than a takeoff into a merge.*

The stream spawns 40 km upwind of `BOMBER_INGRESS` along the ingress→target line, so put the ingress zone where the raid should *become visible*, not where it should appear.

## 4. Wire the script

- [ ] **TRIGGERS** → **New Trigger**
- [ ] Type: **`4 MISSION START`**
- [ ] Action: **`DO SCRIPT FILE`** → browse to `normandy_bomber_intercept.lua`

DCS copies the file into the `.miz` at this point. **If you edit the Lua afterwards you must re-select it in this trigger** — the mission keeps its own copy and will otherwise keep running the old version.

## 5. Save and test

- [ ] Save the mission
- [ ] Fly it once, solo

Verify in order:

- [ ] Readiness message appears on screen within a couple of seconds of mission start
- [ ] `Saved Games/DCS/Logs/dcs.log` contains:
      ```
      [NBI] geometry resolved: ingress -> target = 85 km
      [NBI] started
      ```
- [ ] After 2 minutes: `[NBI] wave 1 started: 1 players, 3 bombers, 0 escorts`
- [ ] **F10 → Jägerleitstelle → Bomberstrom melden** returns a bearing and range
- [ ] Fly the vector and confirm the bombers are actually there

### If something is wrong

| Symptom | Cause |
|---|---|
| `trigger zone 'BOMBER_INGRESS' not found` in the log | Zone name mismatch — check spelling and capitals |
| Wave starts but no bombers appear | Unit type missing from your install. The log names it; change `bomberType` / `escortType` in `M.cfg` |
| No `[NBI]` lines at all | The `DO SCRIPT FILE` trigger did not fire — check the trigger type is MISSION START |
| Startup error message on screen | Reason is in `dcs.log` |

## 6. Optional — do these after it works

- [ ] German flak batteries around `BOMBER_TARGET` (pressure on the bomb run)
- [ ] A Freya/Würzburg radar on the coast as set dressing
- [ ] Mission briefing text: the scenario, and that fighter control is on **F10 → Jägerleitstelle**
- [ ] Adjust difficulty in `M.cfg` — see the tuning table in `README.md`

---

## What you do *not* need to do

The script handles all of this at runtime; do not build it in the Mission Editor:

- Bomber groups, routes, or bombing tasks
- Escort fighters
- Any scaling logic for player count
- Wave timing or sequencing
- F10 radio menu items
- Flags, counters, or scoring triggers
- Any trigger beyond the single `DO SCRIPT FILE`

Adding bombers manually in the ME will not integrate with the scoring — the script only tracks what it spawned.
