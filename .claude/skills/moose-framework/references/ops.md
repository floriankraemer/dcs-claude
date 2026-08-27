# MOOSE Ops and Functional Layers

The high-level systems. These are large, opinionated, FSM-driven classes — read the class page before using one, because each carries its own lifecycle and hook set.

Docs: `Ops.<Class>.html`, `Functional.<Class>.html`.

## Choosing a layer

| You want | Reach for |
|---|---|
| Respawn a template on a timer | `SPAWN` (Core) |
| One AI group flies one scripted mission | `GROUP:Task*` (Wrapper) |
| An AI group with persistent state, waypoints, mission queue, damage/fuel reactions | `FLIGHTGROUP` / `ARMYGROUP` / `NAVYGROUP` |
| A mission definition assignable to any asset | `AUFTRAG` |
| A squadron/base that generates sorties on demand | `AIRWING` + `SQUADRON` |
| An AI "commander" deciding what to attack | `CHIEF` + `COMMANDER` + `INTEL` |
| A whole self-running air war | `EASYGCICAP` (simple) or `CHIEF` (full) |
| Integrated SAM behaviour | `MANTIS` (+ `SHORAD`) |
| Player logistics/troop transport | `CTLD` |
| Player CSAR | `CSAR` |
| Player-facing task board | `PLAYERTASK` |

Rule of thumb: **do not mix layers for the same asset.** A group owned by an `AIRWING` should not also be receiving `GROUP:SetTask()` from your own code — the OpsGroup will fight you for control.

## AUFTRAG — a mission as an object — `Ops.Auftrag.html`

The centrepiece of the Ops layer. An `AUFTRAG` ("mission" in German) describes *what is to be done*, independent of who does it. Assign it to a `FLIGHTGROUP` directly, or hand it to an `AIRWING`/`CHIEF` to assign an asset itself.

Constructors (each returns a configured AUFTRAG):

```
NewCAP  NewCAS  NewGCICAP  NewINTERCEPT  NewESCORT  NewGROUNDESCORT
NewSEAD  NewBAI  NewSTRIKE  NewBOMBING  NewBOMBCARPET  NewBOMBRUNWAY
NewSTRAFING  NewANTISHIP  NewNAVALENGAGEMENT  NewGROUNDATTACK  NewARTY
NewAWACS  NewTANKER  NewRECON  NewFACA  NewORBIT  NewHOVER
NewTROOPTRANSPORT  NewCARGOTRANSPORT  NewRESCUEHELO  NewALERT5
```

Typical shape:

```lua
local auftrag = AUFTRAG:NewCAP(zone, altitude, speed, coordRacetrack, heading, legLength)
auftrag:SetTime(startTime, stopTime)
auftrag:SetPriority(50, true)          -- priority, urgent
auftrag:SetROE(ENUMS.ROE.OpenFire)
auftrag:SetROT(ENUMS.ROT.EvadeFire)
auftrag:SetRequiredAssets(2, 4)        -- min, max
auftrag:SetRepeatOnFailure(2)
auftrag:SetMissionSpeed(UTILS.KnotsToAltKIAS(350, 25000))

flightgroup:AddMission(auftrag)
-- or
airwing:AddMission(auftrag)

function auftrag:OnAfterExecuting(From, Event, To) ... end
function auftrag:OnAfterDone(From, Event, To) ... end
```

Useful state: `auftrag:GetState()`, `:IsExecuting()`, `:IsOver()`, `:GetTargetName()`, and the counters (`Nkills`, `Ndead`, `Ncasualties`).

`Ops.Target` is the companion class — a target abstraction (group, unit, static, coordinate, zone, airbase) that AUFTRAG accepts uniformly.

## OpsGroups — `Ops.OpsGroup.html` and subclasses

`FLIGHTGROUP`, `ARMYGROUP`, `NAVYGROUP` (all extend `OPSGROUP`). A persistent, state-machine-driven wrapper around a DCS group that:

- keeps a **mission queue** and executes AUFTRÄGE in order
- tracks elements (individual units) and their status
- reacts to fuel, ammo, damage, detection
- manages its own waypoints, letting you insert/remove them at runtime

```lua
local fg = FLIGHTGROUP:New("Bandit 1")
fg:SetFuelLowThreshold(0.25)
fg:SetFuelLowRTB(true)
fg:SetDespawnAfterLanding()
fg:AddMission(auftrag)

function fg:OnAfterFuelLow(From, Event, To) ... end
function fg:OnAfterElementDestroyed(From, Event, To, Element) ... end
```

The payoff is that the group *keeps behaving sensibly* without a supervising loop of yours. The cost is that its FSM owns the group — hand-tasking it fights the state machine.

## Airwing / Brigade / Fleet — asset providers

```
LEGION (base class)
├── AIRWING    -- air assets, organised in SQUADRONs
├── BRIGADE    -- ground assets, organised in PLATOONs
└── FLEET      -- naval assets, organised in FLOTILLAs
```

A LEGION owns **assets** (spawn templates plus counts), accepts AUFTRÄGE, decides which asset can fulfil each, spawns it, and recovers it afterwards. This is warehouse-backed: assets are consumed and can run out.

```lua
local aw = AIRWING:New("Airwing HQ", "Blue Airwing")
aw:SetAirbase(AIRBASE:FindByName(AIRBASE.Normandy.Evreux))
aw:AddSquadron(SQUADRON:New("F-16 Template", 8, "Viper Squadron"))
aw:NewPayload("F-16 CAP Loadout", -1, { AUFTRAG.Type.CAP, AUFTRAG.Type.INTERCEPT }, 80)
aw:Start()
aw:AddMission(AUFTRAG:NewCAP(zone, 8000, 400))
```

`COMMANDER` coordinates multiple LEGIONs; `CHIEF` sits above the COMMANDER and decides strategy from an `INTEL` picture — it will generate its own AUFTRÄGE against detected threats, defend zones, and escalate. `CHIEF` is the closest thing MOOSE has to "run the war for me".

`Ops.Operation` groups missions into phased operations.

## Player-facing Ops modules

| Class | What it gives players |
|---|---|
| `Ops.CTLD` | Combat Troop and Logistics Deployment: crates, troops, FOB building, sling loads. Large config surface. |
| `Ops.CSAR` | Downed-pilot rescue, with beacons and pickup zones. |
| `Ops.PlayerTask` | A task board players claim from the F10 menu, backed by `Ops.Target`. |
| `Ops.PlayerRecce` | Player as a scout feeding the AI intel picture. |
| `Ops.AWACS` | Full AWACS with picture calls, threat calls, CAP management, SRS speech. |
| `Ops.ATIS` | Automated ATIS broadcast, optionally via SRS. |
| `Ops.Airboss` | Carrier air operations: the Case I/II/III recovery system, LSO grading. Deep and finicky. |
| `Ops.FlightControl` | AI + player ground/air traffic control at an airbase. |
| `Ops.RecoveryTanker` / `Ops.RescueHelo` | Carrier support aircraft that station themselves correctly. |

`Ops.CTLD` and `Ops.Airboss` are the two with the steepest configuration; budget real time for both and start from the documented examples on the class page.

## Functional modules

Self-contained behaviours, generally older than the Ops layer but still the right tool for their job.

| Class | Purpose |
|---|---|
| `Functional.Mantis` | Integrated air defence: SAM sites go active only when a threat is in range and the EWR sees it. The standard answer to "my SAMs are always radiating". |
| `Functional.Shorad` | Short-range AD that wakes when the site it guards is engaged. Pairs with MANTIS. |
| `Functional.Sead` | Makes SAMs react to incoming ARMs (shut down, relocate). |
| `Functional.Detection` | `DETECTION_AREAS`/`DETECTION_UNITS`/`DETECTION_TYPES` — clusters detected contacts into manageable groups. Foundation for older AI dispatchers. |
| `Functional.Scoring` | Player scoring, with CSV output for a server. |
| `Functional.Range` | Bombing/strafing range with automatic scoring feedback. |
| `Functional.RAT` | Random Air Traffic — civilian/military background traffic between airbases. |
| `Functional.Warehouse` | Physical logistics: assets stored, requested, transported between warehouses. Underpins the LEGION classes. |
| `Functional.ZoneCaptureCoalition` | Capturable zones with coalition state transitions (`Guarded`/`Attacked`/`Captured`/`Empty`). |
| `Functional.Artillery` (`ARTY`) | Fire missions, ammo tracking, relocation. |
| `Functional.Autolase` | Automatic laser designation by JTAC-capable units. |
| `Functional.Designate` | Player-directed designation menus for a JTAC. |
| `Functional.Escort` | Player-commandable AI escort via the F10 menu. |
| `Functional.Suppression` | Ground units take cover and lose effectiveness under fire. |
| `Functional.CleanUp` | Removes wrecks and stuck aircraft from airbases — worth adding on any long-running server. |
| `Functional.AICSAR` | AI-flown CSAR response. |
| `Functional.Fox` | Missile trainer: destroys missiles before impact and reports the outcome. |
| `Functional.ATC_Ground` | Enforces taxi speed limits. |
| `Functional.Tiresias` | Hides ground units from AI aircraft until detected, improving performance and realism. |
| `Functional.Stratego` | Strategic map analysis — chokepoints and attack value. |

## Sound and radio

| Class | Use |
|---|---|
| `Sound.SRS` (`MSRS`) | Text-to-speech and audio over SimpleRadio Standalone. Needs SRS installed server-side and a de-sanitised `MissionScripting.lua` (it shells out). The standard way to get real radio voice. |
| `Sound.RadioQueue` | Serialises transmissions so they do not overlap. |
| `Sound.Radio` / `Sound.UserSound` | In-mission audio files. |
| `Sound.RadioSpeech` | Speech synthesis helpers. |

If a solution depends on SRS, say so explicitly — it is a server-side prerequisite, not something the mission file carries.

## Utilities

```lua
UTILS.MetersToNM()   UTILS.NMToMeters()   UTILS.MetersToFeet()   UTILS.FeetToMeters()
UTILS.MpsToKnots()   UTILS.KnotsToMps()   UTILS.KmphToMps()
UTILS.KnotsToAltKIAS(knots, altitudeFeet)     -- IAS→TAS correction for task speeds
UTILS.ToDegree()  UTILS.ToRadian()  UTILS.Round()  UTILS.RandomGaussian()
UTILS.DeepCopy()  UTILS.OneLineSerialize()  UTILS.PrintTableToLog()
UTILS.SecondsToClock()  UTILS.ClockToSeconds()
UTILS.GetCoalitionName()  UTILS.IsInstanceOf()
UTILS.SaveToFile()  UTILS.LoadFromFile()          -- requires de-sanitisation
```

`Utilities.Enums.html` holds `ENUMS.ROE`, `ENUMS.ROT`, `ENUMS.AlarmState`, `ENUMS.Formation`, `ENUMS.WeaponFlag`, `ENUMS.MissionTask`, callsign tables and more — use these instead of raw DCS numbers.

`Utilities.FiFo` (queues), `Utilities.Profiler` (performance measurement, invaluable when a mission starts stuttering), `Utilities.Socket` (external logging over UDP).

## Persistence caveat

Several Ops classes offer save/load of their state (`AIRWING`, `CHIEF`, `CSAR`, `CTLD` and others). All of it writes files, which needs a de-sanitised `MissionScripting.lua`. On a stock install these calls fail silently or error. DCS's own `world.setPersistenceHandler` (see the `dcs-scripting-engine` skill) is the sanitisation-free alternative for your own state.
