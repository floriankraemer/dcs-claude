# CLAUDE.md

Experimental repo for AI-generated DCS World missions. See `README.md`.

## Before writing DCS Lua

Load the `dcs-scripting-engine` skill. The API signatures and enum names are exact and easy to misremember — do not write `coalition.addGroup`, `world.addEventHandler`, `timer.scheduleFunction` or any `trigger.action.*` call from memory.
For AI tasks, commands and behaviour options, read `references/ai-tasking.md` in that skill.

For non-trivial mission logic, delegate to the `dcs-scripting-expert` subagent.

## Mission script rules

- Lua 5.1 / LuaJIT. No 5.2+ syntax, no `goto`, `math.atan2` exists.
- Pure Mission Scripting Environment API. MOOSE/MIST only as a stated, deliberate dependency.
- Sandboxed environment: no `io`, `lfs`, `os.execute`, no `require` of arbitrary files.
- One global namespace table per script; the Lua state is shared across all scripts in a mission and globals leak.
- `pcall` every entry point that DCS calls into: event handlers, scheduled functions, radio menu callbacks. An unhandled error silently kills the rest of that script. Log with `env.error`.
- Object handles go stale. Check `isExist()` before using a `Unit` or `Group`.
- Metric and radian throughout: metres, kg, seconds, radians.
- Never use raw enum values. `coalition.side.RED`, not `1`.
- Read mission geometry from named trigger zones, not hardcoded coordinates.
- Everything tunable goes in one config table at the top of the file.

## Mission layout

One directory per mission under `missions/<name>/`:

| File | Purpose |
|---|---|
| `<name>.lua` | The mission script. |
| `test_<name>.lua` | Self-check that stubs the DCS API and runs under a plain `lua` interpreter. |
| `README.md` | What the mission does and how it works. |
| `SETUP_CHECKLIST.md` | The Mission Editor steps a human must do by hand. |

No `.miz` files in git — they are opaque zips and unreviewable.

## Testing

Every mission script gets a self-check that runs outside DCS:

```
lua missions/<name>/test_<name>.lua
```

Run it after every change to a mission script. It stubs the DCS API, so it verifies geometry, scaling and accounting logic — not anything that needs the simulator to spawn units. Say so plainly when a change can only be verified in a flight.

## Docs

Long Markdown files: one sentence per line.
Setup instructions are written for someone in front of the Mission Editor — exact zone names, exact menu paths, and every step the script cannot do for itself.
