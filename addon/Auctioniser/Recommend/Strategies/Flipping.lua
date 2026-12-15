-- Flipping: buy listings below the item's usual price and relist them at (up to) that price.
-- A port of web/src/core/recommend/strategies/flipping (see its README.md for the idea and maths).
-- Keep it in step: fixtures/strategy-parity.lua checks this gives the site's results.
local _, ns = ...
local R = ns.Recommend
local Stats, Fees, Money, Round, Clamp = R.Stats, R.Fees, R.Money, R.Round, R.Clamp

local HOUR = 3600
local SALES_SHARE_OF_TURNOVER = 0.5
local CROWDED_SELLERS = 8

local function durationOptions()
  local out = {}
  for i, d in ipairs(Fees.DURATIONS) do out[i] = { value = d, label = d } end
  return out
end

local PARAMS = {
  { key = "reservePercent", kind = "number", label = "Keep in reserve", unit = "percent", default = 20, min = 0, max = 100 },
  { key = "maxItemPercent", kind = "number", label = "Most to put into one item", unit = "percent", default = 25, min = 1, max = 100 },
  { key = "headroomPercent", kind = "number", label = "Headroom to defend a flip", unit = "percent", default = 50, min = 0, max = 300 },
  { key = "minProfit", kind = "number", label = "Minimum profit per item", unit = "copper", default = 10000, min = 0 },
  { key = "minReturnPercent", kind = "number", label = "Minimum return", unit = "percent", default = 15, min = 0, max = 1000 },
  { key = "relistAtPercent", kind = "number", label = "Relist at most at", unit = "percent", default = 100, min = 50, max = 200 },
  { key = "lookbackDays", kind = "number", label = "Price history to use", unit = "days", default = 14, min = 3, max = 21 },
  { key = "minHistoryDays", kind = "number", label = "Days of history needed", unit = "days", default = 4, min = 1, max = 21 },
  { key = "maxVolatilityPercent", kind = "number", label = "Skip items that swing more than", unit = "percent", default = 40, min = 5, max = 200 },
  { key = "maxDaysToSell", kind = "number", label = "Longest expected time to sell", unit = "days", default = 5, min = 1, max = 60 },
  { key = "duration", kind = "select", label = "Relist duration", default = "8h", options = durationOptions() },
  { key = "expectedRelists", kind = "number", label = "Expected expiries before selling", default = 1, min = 0, max = 10, step = 0.5 },
  { key = "maxScanAgeHours", kind = "number", label = "Ignore scans older than", unit = "hours", default = 24, min = 1, max = 24 * 14 },
}

local function marketValue(input, itemKey, listings, p)
  local price = input.market.prices[itemKey]
  local history = listings.history or (price and price.history)
  local stats = Stats.History(history, input.now, p.lookbackDays)
  if stats and stats.days >= p.minHistoryDays then
    return { value = stats.marketValue, stats = stats, fromListings = false }
  end
  local fromLadder = Stats.LadderMedian(listings.levels)
  if fromLadder == nil then return nil end
  return { value = fromLadder, stats = stats, fromListings = true }
end

-- Every way to flip the item: buy the cheapest k price levels and relist just under the next one (or
-- at the price cap). Returns the most profitable that meets every limit, and why others were blocked.
local function bestCandidate(levels, truncated, cap, ctx)
  local p = ctx.p
  local blocked = {}
  local best
  local quantity, cost = 0, 0
  for count = 1, #levels do
    local bought = levels[count]
    if bought.unitPrice >= cap then break end
    quantity = quantity + bought.quantity
    cost = cost + bought.unitPrice * bought.quantity
    local nextLevel = levels[count + 1]
    -- With a capped ladder, what lies beyond the last kept level is unknown: don't plan past it.
    if not nextLevel and truncated then break end
    local relistAt = nextLevel and math.min(nextLevel.unitPrice - 1, cap) or cap
    if relistAt > bought.unitPrice then
      local revenue = relistAt * quantity
      local ahCut = Round(revenue * ctx.cutRate)
      local deposit = Round(quantity * ctx.depositEach * p.expectedRelists)
      local profit = revenue - ahCut - deposit - cost
      local returnRate = cost > 0 and profit / cost or 0
      local daysToSell = ctx.demandPerDay and (quantity + ctx.held) / ctx.demandPerDay or nil
      local reserve = Round((cost * p.headroomPercent) / 100)

      if profit < p.minProfit or profit <= 0 then
        blocked.margin = true
      elseif returnRate * 100 < p.minReturnPercent then
        blocked.margin = true
      elseif daysToSell ~= nil and daysToSell > p.maxDaysToSell then
        blocked.slow = true
      elseif ctx.maxSpend ~= nil and cost + reserve > ctx.maxSpend then
        blocked.expensive = true
      elseif not best or profit > best.profit then
        best = {
          count = count, relistAt = relistAt, quantity = quantity, cost = cost, revenue = revenue,
          ahCut = ahCut, deposit = deposit, profit = profit, returnRate = returnRate,
          daysToSell = daysToSell, reserve = reserve,
        }
      end
    end
  end
  return best, blocked
end

local function pct(x)
  return Round(x * 100) .. "%"
end

local function recommendItem(input, itemKey, listings, info, p, scanAgeHours, gold, skipped)
  local function skip(why)
    skipped[why] = (skipped[why] or 0) + 1
    return nil
  end
  if #listings.levels == 0 then return skip("nothing to buy") end
  local mv = marketValue(input, itemKey, listings, p)
  if not mv or mv.value <= 0 then return skip("no market value") end
  local volatility = mv.stats and mv.stats.volatility or 0
  if not mv.fromListings and volatility * 100 > p.maxVolatilityPercent then return skip("too volatile") end

  local cap = math.floor((mv.value * p.relistAtPercent) / 100)
  if listings.levels[1].unitPrice >= cap then return skip("no cheap listings") end

  local duration = p.duration
  local depositEach = Fees.DepositPerUnit(info and info.vendorPrice, duration)
  local turnover = mv.stats and mv.stats.turnover
  local demandPerDay = (turnover and turnover > 0) and turnover * SALES_SHARE_OF_TURNOVER or nil
  local held = (input.holdings[itemKey] or 0) + (listings.own or 0)
  local maxSpend = gold ~= nil and math.floor((gold * p.maxItemPercent) / 100) or nil

  local best, blocked = bestCandidate(listings.levels, (listings.levelCount or 0) > #listings.levels, cap, {
    cutRate = input.market.cutRate,
    depositEach = depositEach or 0,
    p = p,
    demandPerDay = demandPerDay,
    held = held,
    maxSpend = maxSpend,
  })
  if not best then
    if blocked.expensive then return skip("too expensive for your gold") end
    if blocked.slow then return skip("would take too long to sell") end
    return skip("not enough profit")
  end

  local bought = {}
  for i = 1, best.count do bought[i] = listings.levels[i] end
  local maxUnitPrice = bought[#bought].unitPrice
  local reasons = {}
  local function reason(code, message, severity)
    reasons[#reasons + 1] = { code = code, message = message, severity = severity }
  end

  reason("plan", string.format("Buy %d at up to %s each (%s), relist at %s.", best.quantity, Money(maxUnitPrice), Money(best.cost), Money(best.relistAt)))
  if mv.fromListings then
    reason("little-history", string.format("Only %d days of price history, so the market value (%s) is guessed from today's listings.", mv.stats and mv.stats.days or 0, Money(mv.value)), "warning")
  else
    local odd = mv.stats.outliers > 0 and string.format(" (%d odd days ignored)", mv.stats.outliers) or ""
    reason("market-value", string.format("Market value %s: the usual daily lowest price over %d days%s.", Money(mv.value), mv.stats.days, odd))
  end
  reason("profit", string.format("Profit %s (%s return) after the %s AH cut%s.", Money(best.profit), pct(best.returnRate), pct(input.market.cutRate),
    best.deposit > 0 and (" and " .. Money(best.deposit) .. " of lost deposits") or ""))
  if best.reserve > 0 then
    reason("headroom", string.format("Set aside %s more to buy out anyone who undercuts you.", Money(best.reserve)))
  end
  if best.daysToSell ~= nil then
    reason("time-to-sell", string.format("Should sell in about %d day(s).", math.max(1, Round(best.daysToSell))))
  else
    reason("unknown-demand", "No record of how many get listed each day, so there's no telling how fast it sells.", "warning")
  end
  if volatility >= 0.2 then
    reason("volatile", string.format("Price swings about +/-%s from day to day.", pct(volatility)), "warning")
  end
  if (listings.sellers or 0) >= CROWDED_SELLERS then
    reason("crowded", string.format("%d other sellers: expect to be undercut.", listings.sellers), "warning")
  end
  if held > 0 then
    reason("already-held", string.format("You already have %d (bags, bank, mail or on the AH).", held))
  end
  if depositEach == nil then
    reason("no-vendor-price", "Vendor price unknown, so deposits are not counted.", "warning")
  end
  if scanAgeHours > 2 then
    reason("stale-scan", string.format("Listings are %d hours old: check them, and never pay more than %s each.", Round(scanAgeHours), Money(maxUnitPrice)), "warning")
  end

  local kHistory = mv.fromListings and 0.4 or Clamp((mv.stats and mv.stats.days or 0) / 7, 0.3, 1)
  local kVol = Clamp(1 - volatility / 0.5, 0.2, 1)
  local kFresh = Clamp(1 - (scanAgeHours / p.maxScanAgeHours) * 0.5, 0.5, 1)
  local kDemand = best.daysToSell == nil and 0.6 or Clamp(2 / math.max(best.daysToSell, 0.5), 0.3, 1)
  local kCrowd = (listings.sellers or 0) >= CROWDED_SELLERS and 0.8 or 1
  local confidence = Clamp(kHistory * kVol * kFresh * kDemand * kCrowd, 0.05, 1)

  return {
    itemKey = itemKey,
    action = "buy",
    buy = { quantity = best.quantity, maxUnitPrice = maxUnitPrice, cost = best.cost, levels = bought },
    sell = { to = "auction", unitPrice = best.relistAt, duration = duration },
    expected = { revenue = best.revenue, ahCut = best.ahCut, deposit = best.deposit, cost = best.cost, profit = best.profit },
    reserve = best.reserve,
    confidence = confidence,
    score = Round(best.profit * confidence),
    reasons = reasons,
    marketValue = mv.value,
    daysToSell = best.daysToSell,
  }
end

R.Register({
  id = "flipping",
  name = "Flipping",
  description = "Buy listings cheaper than the item usually sells for, and relist them at its usual price. Needs a recent Auctionator Full Scan.",
  version = 1,
  params = PARAMS,
  Run = function(input, p)
    local notes = {}
    local function note(code, message, severity)
      notes[#notes + 1] = { code = code, message = message, severity = severity }
    end
    local scan = input.market.listings
    if not scan then
      note("no-scan", string.format("No Auctionator Full Scan for %s yet.", input.market.serverKey), "warning")
      return { recommendations = {}, notes = notes }
    end
    local scanAgeHours = math.max(0, (input.now - scan.scannedAt) / HOUR)
    if scanAgeHours > p.maxScanAgeHours then
      note("stale-scan", string.format("The latest Full Scan is %d hours old, more than the %d hours allowed. Run a new one, or raise the limit.", Round(scanAgeHours), p.maxScanAgeHours), "warning")
      return { recommendations = {}, notes = notes }
    end

    local gold = input.character.money
    local skipped = {}
    local recs = {}
    local checked = 0
    for itemKey, listings in pairs(scan.items) do
      checked = checked + 1
      local r = recommendItem(input, itemKey, listings, input.items[itemKey], p, scanAgeHours, gold, skipped)
      if r then recs[#recs + 1] = r end
      R.Yield()
    end
    table.sort(recs, R.ByScore)

    -- Budget: best-scored first, each needing its cost plus headroom.
    local planned = 0
    local spendable = gold ~= nil and math.floor((gold * (100 - p.reservePercent)) / 100) or nil
    if spendable ~= nil then
      for _, r in ipairs(recs) do
        local need = r.buy.cost + (r.reserve or 0)
        if planned + need <= spendable then
          r.withinBudget = true
          planned = planned + need
        else
          r.withinBudget = false
          r.reasons[#r.reasons + 1] = { code = "over-budget", severity = "warning", message = "Not in the plan: better flips use up the budget first." }
        end
      end
      table.sort(recs, function(a, b)
        if a.withinBudget ~= b.withinBudget then return a.withinBudget end
        return R.ByScore(a, b)
      end)
    else
      note("no-gold", "This character's gold isn't known, so there's no budget: every flip is listed.", "warning")
    end

    local why = {}
    for k, n in pairs(skipped) do why[#why + 1] = { k = k, n = n } end
    table.sort(why, function(a, b)
      if a.n ~= b.n then return a.n > b.n end
      return a.k < b.k
    end)
    for i, w in ipairs(why) do why[i] = w.n .. " " .. w.k end
    note("summary", string.format("Checked %d items from a scan %s old: %d worth flipping%s.", checked,
      scanAgeHours < 1 and "under an hour" or (Round(scanAgeHours) .. " hours"), #recs,
      #why > 0 and ("; skipped " .. table.concat(why, ", ")) or ""))
    return { recommendations = recs, notes = notes, budget = { gold = gold, spendable = spendable, planned = planned } }
  end,
})
