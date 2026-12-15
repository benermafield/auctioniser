-- The in-game recommendation engine (ADR-0010): a registry of strategies, their settings, and a
-- runner that spreads the work over several frames.
--
-- The strategies are Lua ports of the website's TypeScript ones (web/src/core/recommend). The site
-- stays the place to tune settings: its "Copy to addon" button makes a settings string that is
-- pasted into the panel here. fixtures/strategy-parity.lua holds the TypeScript results on shared
-- cases; addon/tests/run.lua checks this port gets the same.
local _, ns = ...

local R = {}
ns.Recommend = R

R.SETTINGS_VERSION = 1

---------------------------------------------------------------------------
-- Small helpers shared by the strategies
---------------------------------------------------------------------------
-- Math.round in JavaScript: halves round up.
function R.Round(x)
  return math.floor(x + 0.5)
end

function R.Clamp(x, lo, hi)
  return math.min(hi, math.max(lo, x))
end

local function thousands(n)
  local s = tostring(n)
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

-- 1234567 -> "123g 45s 67c" (zero parts left out), like the site's formatMoney.
function R.Money(copper)
  local sign = copper < 0 and "-" or ""
  local c = R.Round(math.abs(copper))
  local g = math.floor(c / 10000)
  c = c - g * 10000
  local s = math.floor(c / 100)
  c = c - s * 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = thousands(g) .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
  return sign .. table.concat(parts, " ")
end

-- Plain character order, as the site uses for ties (not locale order).
function R.ByScore(a, b)
  if a.score ~= b.score then return a.score > b.score end
  return a.itemKey < b.itemKey
end

---------------------------------------------------------------------------
-- Registry
---------------------------------------------------------------------------
-- A strategy: { id, name, description, version, params = { { key, kind, label, default, min, max,
-- step, unit, options = { {value, label} }, help }, ... }, Run = function(input, params) -> result }
R.strategies = {}

function R.Register(strategy)
  R.strategies[#R.strategies + 1] = strategy
end

function R.ById(id)
  for _, s in ipairs(R.strategies) do
    if s.id == id then return s end
  end
  return nil
end

---------------------------------------------------------------------------
-- Parameters (same rules as web/src/core/recommend/params.ts)
---------------------------------------------------------------------------
local function isFinite(n)
  return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function hasOption(def, v)
  for _, o in ipairs(def.options or {}) do
    if o.value == v then return true end
  end
  return false
end

function R.Defaults(strategy)
  local out = {}
  for _, def in ipairs(strategy.params) do out[def.key] = def.default end
  return out
end

-- Saved values -> valid params: wrong types and unknown options fall back to defaults; numbers clamped.
function R.Sanitise(strategy, raw)
  raw = raw or {}
  local out = {}
  for _, def in ipairs(strategy.params) do
    local v = raw[def.key]
    if def.kind == "number" then
      local n = isFinite(v) and v or def.default
      if def.min then n = math.max(def.min, n) end
      if def.max then n = math.min(def.max, n) end
      out[def.key] = n
    elseif def.kind == "boolean" then
      if type(v) == "boolean" then out[def.key] = v else out[def.key] = def.default end
    else
      if type(v) == "string" and hasOption(def, v) then out[def.key] = v else out[def.key] = def.default end
    end
  end
  return out
end

local function trim(s)
  return (s:match("^%s*(.-)%s*$"))
end

local function paramDef(strategy, key)
  for _, def in ipairs(strategy.params) do
    if def.key == key then return def end
  end
  return nil
end

-- Decode a settings string from the site's "Copy to addon" button:
--   AUC1:<strategyId>:<key>=<value>,...
-- Returns { ok = true, strategyId, params (only the keys given, validated and clamped), warnings }
-- or { ok = false, error }. Same rules as web/src/core/recommend/settingsString.ts.
function R.DecodeSettings(text)
  if type(text) ~= "string" then return { ok = false, error = "Not an Auctioniser settings string." } end
  local version, id, rest = trim(text):match("^AUC(%d+):([%w%-]+):(.*)$")
  if not version then return { ok = false, error = "Not an Auctioniser settings string." } end
  if tonumber(version) ~= R.SETTINGS_VERSION then
    return { ok = false, error = "Settings string version " .. version .. " isn't supported: update the addon." }
  end
  local strategy = R.ById(id)
  if not strategy then return { ok = false, error = 'Unknown strategy "' .. id .. '".' } end

  local params, warnings = {}, {}
  for part in (rest .. ","):gmatch("([^,]*),") do
    local pair = trim(part)
    if pair ~= "" then
      local eq = pair:find("=", 1, true)
      local key = eq and trim(pair:sub(1, eq - 1)) or pair
      local raw = eq and trim(pair:sub(eq + 1)) or ""
      local def = paramDef(strategy, key)
      if not def then
        warnings[#warnings + 1] = 'Unknown setting "' .. key .. '" ignored.'
      elseif def.kind == "number" then
        if not (raw:match("^%-?%d+$") or raw:match("^%-?%d+%.%d+$")) then
          warnings[#warnings + 1] = key .. ': "' .. raw .. '" isn\'t a number, default used.'
        else
          local n = tonumber(raw)
          if def.min and n < def.min then
            warnings[#warnings + 1] = key .. ": " .. raw .. " raised to " .. def.min .. "."
            n = def.min
          end
          if def.max and n > def.max then
            warnings[#warnings + 1] = key .. ": " .. raw .. " lowered to " .. def.max .. "."
            n = def.max
          end
          params[key] = n
        end
      elseif def.kind == "boolean" then
        if raw == "true" or raw == "1" then
          params[key] = true
        elseif raw == "false" or raw == "0" then
          params[key] = false
        else
          warnings[#warnings + 1] = key .. ': "' .. raw .. '" isn\'t true or false, default used.'
        end
      elseif hasOption(def, raw) then
        params[key] = raw
      else
        warnings[#warnings + 1] = key .. ': "' .. raw .. '" isn\'t one of the options, default used.'
      end
    end
  end
  return { ok = true, strategyId = strategy.id, params = params, warnings = warnings }
end

-- The settings string for these params (only non-defaults), as the site writes it.
function R.EncodeSettings(strategy, params)
  local parts = {}
  for _, def in ipairs(strategy.params) do
    local v = params[def.key]
    if v ~= nil and v ~= def.default then
      parts[#parts + 1] = def.key .. "=" .. tostring(v)
    end
  end
  return "AUC" .. R.SETTINGS_VERSION .. ":" .. strategy.id .. ":" .. table.concat(parts, ",")
end

-- Run a strategy now, with saved (possibly stale or partial) params.
function R.Run(strategy, input, rawParams)
  return strategy.Run(input, R.Sanitise(strategy, rawParams))
end

---------------------------------------------------------------------------
-- Spreading work over frames. Long loops call R.Yield(); inside R.Start's coroutine that pauses
-- until the next frame once the slice has used its time, elsewhere (tests, R.Run) it does nothing.
---------------------------------------------------------------------------
R.SLICE_MS = 8          -- per frame, when the client has a millisecond clock
R.SLICE_STEPS = 200     -- per frame, otherwise

local sliceStart, steps = 0, 0
local generation = 0

function R.Yield()
  if not coroutine.running() then return end
  steps = steps + 1
  if debugprofilestop then
    if debugprofilestop() - sliceStart < R.SLICE_MS then return end
  elseif steps < R.SLICE_STEPS then
    return
  end
  coroutine.yield()
end

-- Run job() over as many frames as it needs, then onDone(result) or onDone(nil, err).
-- Starting another job abandons the previous one.
function R.Start(job, onDone)
  generation = generation + 1
  local mine = generation
  local co = coroutine.create(job)
  local function step()
    if mine ~= generation then return end
    steps = 0
    sliceStart = debugprofilestop and debugprofilestop() or 0
    local ok, result = coroutine.resume(co)
    if not ok then
      onDone(nil, result)
    elseif coroutine.status(co) == "dead" then
      onDone(result)
    else
      ns.After(0, step)
    end
  end
  step()
end

function R.IsCurrent(gen)
  return gen == generation
end
