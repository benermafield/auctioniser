-- Robust market statistics and auction house fees: ports of web/src/core/market/stats.ts and
-- web/src/core/pricing/auctionHouse.ts. Keep the arithmetic in the same order as the TypeScript:
-- fixtures/strategy-parity.lua checks both give the same numbers.
local _, ns = ...
local R = ns.Recommend

local DAY = 86400
local MAD_SCALE = 1.4826

local Stats = {}
R.Stats = Stats

function Stats.Median(values)
  local n = #values
  if n == 0 then return nil end
  local s = {}
  for i = 1, n do s[i] = values[i] end
  table.sort(s)
  local mid = math.floor(n / 2)
  if n % 2 == 1 then return s[mid + 1] end
  return (s[mid] + s[mid + 1]) / 2
end

-- points: { { value, weight } }. The value at which half the total weight is below (lower median on ties).
function Stats.WeightedMedian(points)
  local s = {}
  for _, p in ipairs(points) do
    if p.weight > 0 then s[#s + 1] = p end
  end
  table.sort(s, function(a, b) return a.value < b.value end)
  local total = 0
  for _, p in ipairs(s) do total = total + p.weight end
  if total == 0 then return nil end
  local acc = 0
  for _, p in ipairs(s) do
    acc = acc + p.weight
    if acc >= total / 2 then return p.value end
  end
  return s[#s].value
end

function Stats.Mad(values)
  local m = Stats.Median(values)
  if m == nil then return nil end
  local d = {}
  for i, v in ipairs(values) do d[i] = math.abs(v - m) end
  return Stats.Median(d)
end

-- history: { { day (unix seconds), minBuyout, available? } }.
-- Returns { marketValue, days, outliers, volatility, typicalAvailable?, turnover? } or nil.
function Stats.History(history, now, lookbackDays, recentDays)
  if not history or #history == 0 then return nil end
  recentDays = recentDays or 3
  local since = now - lookbackDays * DAY
  local window = {}
  for _, d in ipairs(history) do
    if d.day > since and d.minBuyout > 0 then window[#window + 1] = d end
  end
  if #window == 0 then return nil end

  -- Hampel filter: drop days more than 3 scaled MADs from the median (spread at least 10% of it).
  local lows = {}
  for i, d in ipairs(window) do lows[i] = d.minBuyout end
  local m = Stats.Median(lows)
  local spread = math.max(MAD_SCALE * (Stats.Mad(lows) or 0), 0.1 * m)
  local kept = {}
  for _, d in ipairs(window) do
    if math.abs(d.minBuyout - m) <= 3 * spread then kept[#kept + 1] = d end
  end

  local recentSince = now - recentDays * DAY
  local points, keptLows = {}, {}
  for i, d in ipairs(kept) do
    points[i] = { value = d.minBuyout, weight = d.day >= recentSince and 2 or 1 }
    keptLows[i] = d.minBuyout
  end
  local marketValue = Stats.WeightedMedian(points)
  local volatility = marketValue > 0 and (MAD_SCALE * (Stats.Mad(keptLows) or 0)) / marketValue or 0

  local withAvail = {}
  for _, d in ipairs(window) do
    if d.available ~= nil then withAvail[#withAvail + 1] = d end
  end
  table.sort(withAvail, function(a, b) return a.day < b.day end)

  local stats = {
    marketValue = R.Round(marketValue),
    days = #kept,
    outliers = #window - #kept,
    volatility = volatility,
  }
  if #withAvail > 0 then
    local avail = {}
    for i, d in ipairs(withAvail) do avail[i] = d.available end
    stats.typicalAvailable = Stats.Median(avail)
  end
  if #withAvail >= 2 then
    local sum = 0
    for i = 2, #withAvail do sum = sum + math.abs(withAvail[i].available - withAvail[i - 1].available) end
    stats.turnover = sum / (#withAvail - 1)
  end
  return stats
end

-- Quantity-weighted median unit price of current listings.
function Stats.LadderMedian(levels)
  local points = {}
  for i, l in ipairs(levels) do points[i] = { value = l.unitPrice, weight = l.quantity } end
  local v = Stats.WeightedMedian(points)
  return v and R.Round(v) or nil
end

---------------------------------------------------------------------------
-- Auction house rules (not yet confirmed in game: open question Q4)
---------------------------------------------------------------------------
local Fees = {}
R.Fees = Fees

Fees.AH_CUT = { faction = 0.05, neutral = 0.15 }
Fees.DURATIONS = { "2h", "8h", "24h" }
Fees.DEPOSIT_RATE = { ["2h"] = 0.05, ["8h"] = 0.2, ["24h"] = 0.6 }

function Fees.IsNeutral(houseKey)
  return houseKey:sub(-8) == "-Neutral"
end

function Fees.CutRate(houseKey)
  return Fees.IsNeutral(houseKey) and Fees.AH_CUT.neutral or Fees.AH_CUT.faction
end

-- Deposit for posting one unit, or nil when the vendor price is unknown.
function Fees.DepositPerUnit(vendorPrice, duration)
  if vendorPrice == nil then return nil end
  return math.floor(vendorPrice * Fees.DEPOSIT_RATE[duration])
end
