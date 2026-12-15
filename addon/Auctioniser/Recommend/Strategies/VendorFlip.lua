-- Vendor flip: buy listings priced below what a vendor pays for the item, and sell them to a vendor.
-- A port of web/src/core/recommend/strategies/vendor-flip; fixtures/strategy-parity.lua keeps it in step.
local _, ns = ...
local R = ns.Recommend
local Money, Round = R.Money, R.Round

local HOUR = 3600

R.Register({
  id = "vendor-flip",
  name = "Vendor flip",
  description = "Buy listings priced below what a vendor pays for the item, then sell them to a vendor. Small but safe profits.",
  version = 1,
  params = {
    { key = "minProfit", kind = "number", label = "Minimum profit per item", unit = "copper", default = 100, min = 0 },
    { key = "minMarginPercent", kind = "number", label = "Minimum margin per listing", unit = "percent", default = 5, min = 0, max = 100 },
    { key = "maxScanAgeHours", kind = "number", label = "Ignore scans older than", unit = "hours", default = 6, min = 1, max = 24 * 14 },
  },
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
    local ageHours = math.max(0, (input.now - scan.scannedAt) / HOUR)
    if ageHours > p.maxScanAgeHours then
      note("stale-scan", string.format("The latest Full Scan is %d hours old, more than the %d hours allowed.", Round(ageHours), p.maxScanAgeHours), "warning")
      return { recommendations = {}, notes = notes }
    end

    local recs = {}
    local unknownVendor, checked = 0, 0
    for itemKey, listings in pairs(scan.items) do
      checked = checked + 1
      local info = input.items[itemKey]
      local vendor = info and info.vendorPrice
      if not vendor or vendor == 0 then
        unknownVendor = unknownVendor + 1
      else
        local limit = vendor * (1 - p.minMarginPercent / 100)
        local levels = {}
        local quantity, cost = 0, 0
        for _, l in ipairs(listings.levels) do
          if l.unitPrice < limit then
            levels[#levels + 1] = l
            quantity = quantity + l.quantity
            cost = cost + l.quantity * l.unitPrice
          end
        end
        local revenue = quantity * vendor
        local profit = revenue - cost
        if #levels > 0 and profit >= p.minProfit and profit > 0 then
          local maxUnitPrice = levels[#levels].unitPrice
          local reasons = {
            { code = "plan", message = string.format("Buy %d at up to %s each (%s), sell to a vendor for %s each.", quantity, Money(maxUnitPrice), Money(cost), Money(vendor)) },
            { code = "profit", message = string.format("Profit %s, with no AH cut or deposit.", Money(profit)) },
          }
          if ageHours > 1 then
            reasons[#reasons + 1] = { code = "stale-scan", severity = "warning", message = string.format("Listings are %d hours old: they may be gone.", Round(ageHours)) }
          end
          local confidence = math.max(0.3, 1 - ageHours / p.maxScanAgeHours / 2)
          recs[#recs + 1] = {
            itemKey = itemKey,
            action = "buy",
            buy = { quantity = quantity, maxUnitPrice = maxUnitPrice, cost = cost, levels = levels },
            sell = { to = "vendor", unitPrice = vendor },
            expected = { revenue = revenue, ahCut = 0, deposit = 0, cost = cost, profit = profit },
            confidence = confidence,
            score = Round(profit * confidence),
            reasons = reasons,
          }
        end
      end
      R.Yield()
    end
    table.sort(recs, R.ByScore)

    local gold = input.character.money
    local planned = 0
    if gold ~= nil then
      for _, r in ipairs(recs) do
        r.withinBudget = planned + r.buy.cost <= gold
        if r.withinBudget then
          planned = planned + r.buy.cost
        else
          r.reasons[#r.reasons + 1] = { code = "over-budget", severity = "warning", message = "Not enough gold after the better ones." }
        end
      end
      table.sort(recs, function(a, b)
        if a.withinBudget ~= b.withinBudget then return a.withinBudget end
        return R.ByScore(a, b)
      end)
    end
    note("summary", string.format("Checked %d items: %d sell to a vendor for more than they cost.%s", checked, #recs,
      unknownVendor > 0 and string.format(" %d have no known vendor price.", unknownVendor) or ""))
    return { recommendations = recs, notes = notes, budget = { gold = gold, spendable = gold, planned = planned } }
  end,
})
