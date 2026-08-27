---
name: lua
description: Use when writing or reviewing Lua code — Lua 5.1/5.4 and LuaJIT idioms, tables, metatables and OOP, closures and varargs, scoping, error handling with pcall, modules, iterators/coroutines, string patterns, and performance/GC. Trigger on "write Lua", "review this Lua", "Lua best practice", "metatable", "pcall", "LuaJIT", ".lua file", or before/after implementing Lua logic. For DCS World mission scripting pair with the dcs-scripting-engine skill.
---

# Lua

## Version first

Behaviour differs enough between versions to matter. Establish which one before writing:

| Feature | 5.1 / LuaJIT | 5.2 | 5.3+ |
|---|---|---|---|
| Integers | none — all numbers are doubles | none | true integer subtype, `//`, `%` on ints |
| `goto` | LuaJIT only | yes | yes |
| Varargs | `...` (5.0 `arg` gone) | `...` | `...` |
| Environments | `setfenv`/`getfenv` | `_ENV` | `_ENV` |
| `unpack` | global `unpack` | `table.unpack` | `table.unpack` |
| Bit ops | LuaJIT `bit` library | none | native `& | ~ << >>` |
| Integer division | `math.floor(a/b)` | same | `a // b` |

Embedded hosts pin the version: DCS World, Roblox (Luau), Neovim (LuaJIT), Redis (5.1), Nginx/OpenResty (LuaJIT), Löve (LuaJIT). Write for the host's version, not the newest.

## Scoping — `local` is not optional

Every variable is global unless declared `local`. Globals are a table lookup, are visible to every other script sharing the state, and are the top source of bugs in embedded Lua.

```lua
local function process(items)   -- local function, not `function process`
  local total = 0
  for _, v in ipairs(items) do total = total + v end
  return total
end
```

Cache hot globals and library functions as locals in tight loops:

```lua
local floor, insert = math.floor, table.insert
```

`local function f` (not `local f = function`) so the body can recurse.

## Truthiness

Only `false` and `nil` are falsy. **`0` and `""` are true.** Test explicitly:

```lua
if count ~= 0 then ... end          -- not `if count then`
if s ~= nil then ... end            -- when false is a valid value
local name = opts.name or "default" -- fine when false isn't meaningful
```

`x == nil` and `x == false` are different; `or`-defaulting silently replaces a legitimate `false`.

## Tables

One data structure: array part (1..n) and hash part.

```lua
local t = { 10, 20, 30, colour = "red" }
#t          -- 3 — length of the ARRAY part, undefined if there are holes
```

- `ipairs` stops at the first `nil`. `pairs` visits everything in unspecified order.
- **Never `nil` a middle element of an array you still index with `#` or `ipairs`.** Use `table.remove(t, i)` (shifts) or tombstone-and-compact.
- Deleting while iterating with `pairs` is allowed only for the current key (assigning `nil`); adding new keys during iteration is undefined.
- Sorting needs a strict weak ordering — a comparator returning `true` for equal elements raises "invalid order function".

```lua
table.insert(t, v)      table.insert(t, pos, v)
table.remove(t)         table.remove(t, pos)
table.concat(t, ", ")   -- strings/numbers only
table.sort(t, function(a, b) return a.score > b.score end)
```

Preferring `t[#t+1] = v` over `table.insert(t, v)` is a real (small) win in hot loops.

## Strings

Immutable. Concatenating in a loop is O(n²) — accumulate into a table and `table.concat` once.

```lua
local parts = {}
for i = 1, n do parts[#parts + 1] = render(i) end
local s = table.concat(parts)
```

Lua patterns are **not** regex: `%` is the escape (not `\`), no alternation, no `{n,m}`. Classes: `%a %d %s %w %p %l %u`, negated by uppercasing (`%D`). Quantifiers `* + - ?` (`-` is lazy). Anchors `^ $`. `%b()` matches balanced pairs, `%f[set]` is a frontier.

```lua
for k, v in ("a=1,b=2"):gmatch("(%w+)=(%w+)") do ... end
local clean = s:gsub("%s+", " ")            -- NOTE: gsub returns 2 values
local clean = (s:gsub("%s+", " "))          -- parenthesise to keep only the string
```

That second return value silently becomes an extra argument if you pass `s:gsub(...)` straight into a call — a classic bug.

`string.format` for anything with structure; `("%d"):format(x)` also works via the string metatable.

## Functions, closures, varargs

Multiple returns collapse to one unless the call is the last expression in a list:

```lua
local a, b = f()          -- both
local t = { f() }         -- all returns
local t = { f(), 1 }      -- only the first
print((f()))              -- forced to one
```

Varargs:

```lua
local function log(fmt, ...)
  local n = select("#", ...)          -- counts nils correctly; #{...} does not
  return string.format(fmt, ...)
end
```

`table.pack(...)` / `table.unpack(t, 1, t.n)` (5.2+) preserves embedded nils; on 5.1 use `select("#", ...)`.

Closures capture upvalues by reference — the loop-variable trap:

```lua
for i = 1, 3 do
  fns[i] = function() return i end     -- fine in Lua: each iteration gets a fresh `i`
end
```

Unlike JavaScript's `var`, Lua's numeric-`for` variable is per-iteration. But a variable declared *outside* the loop is shared.

## Metatables and OOP

```lua
local Account = {}
Account.__index = Account

function Account.new(balance)
  return setmetatable({ balance = balance or 0 }, Account)
end

function Account:deposit(n)      -- `self` implicit via `:`
  self.balance = self.balance + n
  return self
end

local a = Account.new(100):deposit(50)
```

Inheritance:

```lua
local Savings = setmetatable({}, { __index = Account })
Savings.__index = Savings
function Savings.new(b, rate)
  local o = Account.new(b)
  o.rate = rate
  return setmetatable(o, Savings)
end
```

Key metamethods: `__index` (read miss — table or function), `__newindex` (write miss), `__call`, `__tostring`, `__eq/__lt/__le`, `__len`, `__add` etc., `__close` (5.4), `__gc`, `__mode` (`"k"`/`"v"` for weak tables), `__metatable` (locks it).

`__index` as a table is a plain fallback lookup and is fast; as a function it runs on every miss — do not put one on a hot path. `__eq` only fires when both operands are tables (5.3+: same type) — it never makes a table equal a number.

Strict-mode guard for catching accidental globals:

```lua
setmetatable(_G, { __newindex = function(_, k) error("global write: " .. k, 2) end })
```

## Errors

```lua
local ok, err = pcall(risky, arg)
local ok, err = xpcall(risky, debug.traceback, arg)   -- traceback at throw site
if not ok then ... end
```

- `error(msg, level)` — level `1` (default) blames the erroring line, `2` blames the caller. Argument-validation errors should use `2`.
- `error(table)` propagates a value, not a string — good for typed errors; `tostring` it before logging.
- `assert(v, msg)` returns its arguments on success, so `local f = assert(io.open(path))` is idiomatic. It builds the message string eagerly — do not `assert(x, expensive())` in a hot loop.
- Never `pcall` around a whole subsystem and discard the error. Log it.
- `pcall` cannot catch a hard error in a metamethod-free C boundary crash, and stack overflow surfaces as a normal error.

Return-value error convention (`nil, err`) beats throwing for expected failures:

```lua
local function parse(s)
  local n = tonumber(s)
  if not n then return nil, "not a number: " .. s end
  return n
end
```

## Modules

```lua
-- mymod.lua
local M = {}

function M.greet(name) return "hi " .. name end

return M
```

```lua
local mymod = require("mymod")
```

`require` caches in `package.loaded`; the module body runs once. Never call `module()` (5.1, deprecated — it pollutes globals). Do not rely on `require` in sandboxed embeddings (DCS, Redis) — check first.

## Iterators and coroutines

```lua
local function range(n)
  local i = 0
  return function()               -- stateful closure iterator
    i = i + 1
    if i <= n then return i end
  end
end
for i in range(3) do ... end
```

Stateless iterators (`f, state, control`) allocate nothing per loop and are what `ipairs` uses — worth it only when profiling says so.

```lua
local co = coroutine.create(function(a)
  local b = coroutine.yield(a + 1)
  return b * 2
end)
local ok, v = coroutine.resume(co, 1)   -- ok=true, v=2
coroutine.status(co)                    -- "suspended" | "running" | "normal" | "dead"
```

`coroutine.wrap` gives a callable that propagates errors instead of returning `false, err` — nicer for iterators, worse for supervision. You cannot yield across a C-call boundary in 5.1 (LuaJIT lifts this in many cases; 5.2+ has `pcall`/metamethod yield support).

## Performance

- Localise globals and methods used in loops.
- Preallocate when the size is known: `table.new(n, 0)` on LuaJIT; otherwise fill sequentially and avoid rehashing.
- Avoid creating tables/closures inside hot loops — that is the main GC pressure source.
- String concat in loops → `table.concat`.
- `#t` is O(log n)-ish binary search, not O(1); hoist it out of loops.
- `pairs` is slower than `ipairs`/numeric `for`; use array parts for hot data.
- `collectgarbage("count")` to measure, `collectgarbage("step"/"setpause"/"setstepmul")` to tune. In 5.4, generational mode (`collectgarbage("generational")`) helps allocation-heavy workloads.
- LuaJIT: avoid NYI constructs in hot traces (`pairs` is compiled, but `string.gsub` callbacks, varargs in some shapes, and `pcall` inside loops can abort traces). `jit.off(fn)` on rarely-run cold code.

## Review checklist

1. Every variable `local` unless a global is genuinely intended.
2. No `if x then` where `x` may legitimately be `0` or `""`.
3. `#t` / `ipairs` not used on tables with holes.
4. `gsub`/`find` second return value not leaking into a call.
5. `select("#", ...)` for vararg counts that may contain nils.
6. `pcall`/`xpcall` around anything crossing a trust or host boundary, and the error is logged, not swallowed.
7. `error(msg, 2)` for argument validation.
8. No string concatenation in a loop.
9. Metatable `__index` functions off hot paths.
10. Version-appropriate API (`unpack` vs `table.unpack`, bit ops, integer division).
11. Modules return a table; no `module()`.
12. Nothing depends on `pairs` ordering.
