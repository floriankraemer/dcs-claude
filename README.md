# dcs-claude

Experimental repository for AI-generated DCS World content.

The goal is to find out how far Claude can be pushed on DCS World mission work: writing Mission Scripting Environment Lua, designing dynamic mission logic, and producing the Mission Editor setup instructions a human still has to follow by hand.
Nothing here is a finished product.
Missions are experiments, and each one is as much a test of the workflow as it is a mission.

## What is in here

| Path | What it is |
|---|---|
| `missions/` | One directory per mission: the Lua script, a self-check, a README and a Mission Editor setup checklist. |
| `.claude/agents/` | The `dcs-scripting-expert` subagent used to write and review mission Lua. |
| `.claude/skills/` | Reference material loaded on demand: the DCS Mission Scripting Environment API, and Lua conventions. |

Missions do **not** ship as `.miz` files.
A mission is a Lua script plus written instructions for the handful of things the script cannot do for itself — placing client slots and trigger zones, and wiring up the `DO SCRIPT FILE` trigger.
That split keeps the interesting part reviewable in git, and keeps the Mission Editor work down to a few minutes.

## Current missions

- **`missions/normandy-bomber-intercept`** — Luftwaffe bomber interception on the Normandy map, scaling at runtime for 1–6 players. Waves, delayed escort, fighter-control radio menu, scoring. Pure DCS scripting engine API, no MOOSE or MIST.

## Running a mission

1. Read the mission's `SETUP_CHECKLIST.md` and build the Mission Editor part.
2. Put the mission's `.lua` next to the `.miz`, or load it via `DO SCRIPT FILE`.
3. Fly it.

## Testing

Mission scripts come with a self-check that stubs enough of the DCS API to load the script outside the simulator and exercise the logic that does not need a running simulation.

```
lua missions/normandy-bomber-intercept/test_normandy_bomber_intercept.lua
```

This catches syntax errors, geometry and scaling maths, and wave accounting.
It cannot catch anything that depends on the simulator actually spawning units — that still needs a flight.

## Conventions

- Target Lua 5.1 / LuaJIT, which is what DCS runs.
- Pure Mission Scripting Environment API by default. Framework dependencies (MOOSE, MIST) must be a deliberate, stated choice.
- One global namespace table per script — the mission Lua state is shared and globals leak.
- Everything tunable lives in a config table at the top of the script.
- Mission geometry comes from named trigger zones, not hardcoded coordinates, so a mission can be moved without editing code.
