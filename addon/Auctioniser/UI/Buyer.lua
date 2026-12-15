-- Buying a recommendation at the Auction House (ADR-0010, stage 2).
--
-- Safety rules:
--  * Every purchase needs a real click on the panel's button: nothing is bought automatically.
--  * Before each purchase the live listings are checked again, and only listings at or below the
--    recommendation's "pay at most" price are used, never more than the recommended quantity.
--  * Stackable items (commodities) are bought in two clicks: the first asks the game for the price
--    (StartCommoditiesPurchase), the second confirms it. If the game's price is above what the check
--    showed, the purchase is cancelled and the listings are checked again.
--  * Single auctions are bought one per click with PlaceBid, at their buyout.
--
-- The C_AuctionHouse calls follow other WoW: Forever addons that buy (AuctionatorSniperBuyout).
local _, ns = ...

local Buyer = {
  state = "idle",
  status = "",
  bought = {},          -- itemKey -> units bought this session
}
ns.Buyer = Buyer

Buyer.TIMEOUT = 6       -- seconds to wait for the auction house to answer

local ahOpen = false
local gen = 0           -- bumps whenever the target or state changes, so stale callbacks are ignored
local target            -- { itemKey, itemID, name, maxUnitPrice, wanted, maxStack }
local plan              -- what the latest check found: { kind, quantity, total, auctionID?, buyout? }
local locked            -- total the game locked in for a commodity purchase

local function money()
  local m = GetMoney and GetMoney()
  if ns.IsSecret(m) then return nil end
  return tonumber(m)
end

local function changed()
  if Buyer.onChange then Buyer.onChange() end
end

local function set(state, status)
  Buyer.state = state
  Buyer.status = status or ""
  changed()
end

-- Something happened worth telling (a purchase, a cancelled lock); then look at the listings again.
local function recheck(note)
  Buyer.note = note
  Buyer.Check()
end

local function remaining()
  if not target then return 0 end
  return math.max(0, target.wanted - (Buyer.bought[target.itemKey] or 0))
end
Buyer.Remaining = remaining

function Buyer.IsAuctionHouseOpen()
  return ahOpen
end

-- After a /reload at the auction house there's no AUCTION_HOUSE_SHOW: check the window itself.
ns.OnReady(function()
  local ah = AuctionHouseFrame or AuctionFrame
  if ah and ah.IsShown and ah:IsShown() then ahOpen = true end
end)

function Buyer.Target()
  return target
end

function Buyer.Plan()
  return plan
end

---------------------------------------------------------------------------
-- Pure helpers (tested directly)
---------------------------------------------------------------------------
-- rows: commodity search results { unitPrice, quantity, containsOwnerItem, containsAccountItem }.
-- The cheapest units at or below maxUnitPrice, up to `wanted`, skipping rows with our own auctions.
function Buyer.PlanCommodity(rows, maxUnitPrice, wanted)
  local sorted = {}
  for _, r in ipairs(rows) do sorted[#sorted + 1] = r end
  table.sort(sorted, function(a, b) return (a.unitPrice or 0) < (b.unitPrice or 0) end)
  local quantity, total = 0, 0
  for _, r in ipairs(sorted) do
    local price, n = tonumber(r.unitPrice), tonumber(r.quantity)
    if not price or not n or price <= 0 or n <= 0 then
      -- unusable row
    elseif price > maxUnitPrice then
      break
    elseif not (r.containsOwnerItem or r.containsAccountItem) then
      local take = math.min(n, wanted - quantity)
      quantity = quantity + take
      total = total + take * price
      if quantity >= wanted then break end
    end
  end
  if quantity == 0 then return nil end
  return { kind = "commodity", quantity = quantity, total = total }
end

-- rows: item search results { auctionID, buyoutAmount, quantity, itemLink, containsOwnerItem, ... }.
-- The cheapest single auction (per unit) at or below maxUnitPrice, no bigger than `wanted`, of this itemKey.
function Buyer.PickAuction(rows, itemKey, itemID, maxUnitPrice, wanted)
  local best
  for _, r in ipairs(rows) do
    local buyout, n = tonumber(r.buyoutAmount), tonumber(r.quantity) or 1
    local key = ns.ItemKeyFor(r.itemLink, itemID)
    if r.auctionID and buyout and buyout > 0 and n > 0 and n <= wanted and key == itemKey
      and not (r.containsOwnerItem or r.containsAccountItem) then
      local unit = buyout / n
      if unit <= maxUnitPrice then
        if not best or unit < best.unit or (unit == best.unit and r.auctionID < best.auctionID) then
          best = { kind = "item", auctionID = r.auctionID, buyout = buyout, quantity = n, total = buyout, unit = unit }
        end
      end
    end
  end
  return best
end

---------------------------------------------------------------------------
-- Talking to the auction house
---------------------------------------------------------------------------
local function enqueue(fn)
  local queue = type(Auctionator) == "table" and type(Auctionator.AH) == "table" and Auctionator.AH.Queue
  if type(queue) == "table" and type(queue.Enqueue) == "function" then
    queue:Enqueue(fn)
  else
    fn()
  end
end

local function after(seconds, myGen, fn)
  ns.After(seconds, function()
    if myGen == gen then fn() end
  end)
end

local function sortOrder(name, fallback)
  return Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder[name] or fallback
end

local function itemKeyStruct()
  return C_AuctionHouse.MakeItemKey(target.itemID)
end

local function cancelLock()
  if Buyer.state == "locking" or Buyer.state == "confirm" then
    if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
  end
  locked = nil
end

local function isCommodity(cb)
  local key = itemKeyStruct()
  local function fallback()
    -- Not known yet: stackable goods are commodities.
    cb((target.maxStack or 1) > 1)
  end
  local ah = type(Auctionator) == "table" and type(Auctionator.AH) == "table" and Auctionator.AH
  if ah and type(ah.GetItemKeyInfo) == "function" then
    local myGen = gen
    local answered = false
    ah.GetItemKeyInfo(key, function(info)
      if myGen ~= gen or answered then return end
      answered = true
      if info then cb(info.isCommodity == true) else fallback() end
    end)
    after(Buyer.TIMEOUT, myGen, function()
      if not answered then
        answered = true
        fallback()
      end
    end)
    return
  end
  local info = C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo(key)
  if info then cb(info.isCommodity == true) else fallback() end
end

-- Look at the live listings for the target and work out what one click would buy.
function Buyer.Check()
  if not target then return end
  cancelLock()
  gen = gen + 1
  plan = nil
  if remaining() <= 0 then return set("done", "All bought. Relist them when you're ready.") end
  if not ahOpen then return set("closed", "Open the Auction House to buy.") end
  if not C_AuctionHouse or not C_AuctionHouse.SendSearchQuery then
    return set("error", "This game client's auction house can't be used for buying.")
  end
  set("searching", "Checking the current listings...")
  local myGen = gen
  isCommodity(function(commodity)
    if myGen ~= gen then return end
    target.commodity = commodity
    enqueue(function()
      if myGen ~= gen or not ahOpen then return end
      if commodity then
        C_AuctionHouse.SendSearchQuery(itemKeyStruct(), { { sortOrder = sortOrder("Price", 0), reverseSort = false } }, false)
      else
        C_AuctionHouse.SendSearchQuery(itemKeyStruct(), { { sortOrder = sortOrder("Buyout", 4), reverseSort = false } }, true)
      end
    end)
    after(Buyer.TIMEOUT, myGen, function()
      if Buyer.state == "searching" then set("error", "The auction house didn't answer. Try again.") end
    end)
  end)
end

local function readyStatus()
  local gold = money()
  if gold and gold < plan.total then
    return set("poor", string.format("%d available at up to %s, but that costs %s and you have %s.",
      plan.quantity, ns.Recommend.Money(target.maxUnitPrice), ns.Recommend.Money(plan.total), ns.Recommend.Money(gold)))
  end
  local left = remaining()
  set("ready", string.format("%d of the %d still wanted are listed at or below %s.", plan.quantity, left, ns.Recommend.Money(target.maxUnitPrice)))
end

local function onCommodityResults(itemID)
  if Buyer.state ~= "searching" or not target or itemID ~= target.itemID then return end
  local rows = {}
  for i = 1, (C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0) do
    local info = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
    if type(info) == "table" then rows[#rows + 1] = info end
  end
  plan = Buyer.PlanCommodity(rows, target.maxUnitPrice, remaining())
  if not plan then
    return set("none", "Nothing listed at or below " .. ns.Recommend.Money(target.maxUnitPrice) .. " any more.")
  end
  readyStatus()
end

local function onItemResults(itemKey)
  if Buyer.state ~= "searching" or not target or type(itemKey) ~= "table" or itemKey.itemID ~= target.itemID then return end
  local rows = {}
  for i = 1, (C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0) do
    local info = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
    if type(info) == "table" then rows[#rows + 1] = info end
  end
  plan = Buyer.PickAuction(rows, target.itemKey, target.itemID, target.maxUnitPrice, remaining())
  if not plan then
    return set("none", "No single auction at or below " .. ns.Recommend.Money(target.maxUnitPrice) .. " each any more.")
  end
  readyStatus()
end

local function purchased(quantity)
  Buyer.bought[target.itemKey] = (Buyer.bought[target.itemKey] or 0) + quantity
  local text = string.format("Bought %d %s.", quantity, target.name or target.itemKey)
  ns.Print(text)
  recheck(text)
end

---------------------------------------------------------------------------
-- The button. Must only ever run from a click: purchases need one.
---------------------------------------------------------------------------
function Buyer.ButtonLabel()
  local s = Buyer.state
  if s == "ready" and plan then
    if plan.kind == "commodity" then return string.format("Buy %d for %s", plan.quantity, ns.Recommend.Money(plan.total)) end
    return string.format("Buy %d for %s", plan.quantity, ns.Recommend.Money(plan.total))
  elseif s == "confirm" then
    return string.format("Confirm %d for %s", plan.quantity, ns.Recommend.Money(locked))
  elseif s == "searching" or s == "locking" or s == "buying" then
    return "Waiting..."
  elseif s == "done" or s == "idle" then
    return "Buy"
  end
  return "Check again"
end

function Buyer.ButtonEnabled()
  local s = Buyer.state
  if s == "searching" or s == "locking" or s == "buying" or s == "done" or s == "idle" then return false end
  if s == "closed" then return ahOpen end
  return true
end

function Buyer.Click()
  if not target then return end
  if ns.InCombat() then return set("error", "Not in combat.") end
  local s = Buyer.state
  if s ~= "ready" and s ~= "confirm" then return Buyer.Check() end
  if not ahOpen then return set("closed", "Open the Auction House to buy.") end
  local myGen = gen

  if s == "ready" and plan.kind == "item" then
    if plan.buyout / plan.quantity > target.maxUnitPrice or plan.quantity > remaining() then return Buyer.Check() end
    set("buying", string.format("Buying %d for %s...", plan.quantity, ns.Recommend.Money(plan.buyout)))
    C_AuctionHouse.PlaceBid(plan.auctionID, plan.buyout)
    after(Buyer.TIMEOUT, myGen, function()
      if Buyer.state == "buying" then recheck("No answer from the auction house.") end
    end)
  elseif s == "ready" then
    if plan.total > plan.quantity * target.maxUnitPrice or plan.quantity > remaining() then return Buyer.Check() end
    set("locking", "Asking the auction house for the price...")
    C_AuctionHouse.StartCommoditiesPurchase(target.itemID, plan.quantity)
    after(Buyer.TIMEOUT, myGen, function()
      if Buyer.state == "locking" then
        cancelLock()
        set("error", "The auction house didn't give a price. Try again.")
      end
    end)
  else -- confirm
    if not locked or locked > plan.total then return Buyer.Check() end
    set("buying", string.format("Buying %d for %s...", plan.quantity, ns.Recommend.Money(locked)))
    C_AuctionHouse.ConfirmCommoditiesPurchase(target.itemID, plan.quantity)
    after(Buyer.TIMEOUT, myGen, function()
      if Buyer.state == "buying" then recheck("No answer from the auction house.") end
    end)
  end
end

---------------------------------------------------------------------------
-- Choosing what to buy
---------------------------------------------------------------------------
-- rec: a recommendation with a buy plan. info: the item's details (name, maxStack) if known.
function Buyer.Select(rec, info)
  cancelLock()
  Buyer.note = nil
  gen = gen + 1
  plan = nil
  if not rec or not rec.buy then
    target = nil
    return set("idle", "")
  end
  target = {
    itemKey = rec.itemKey,
    itemID = ns.ItemIDFromKey(rec.itemKey),
    name = info and info.name,
    maxStack = info and info.maxStack,
    maxUnitPrice = rec.buy.maxUnitPrice,
    wanted = rec.buy.quantity,
  }
  Buyer.Check()
end

function Buyer.Clear()
  Buyer.Select(nil)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.On("AUCTION_HOUSE_SHOW", function()
  ahOpen = true
  if target and (Buyer.state == "closed" or Buyer.state == "idle") then Buyer.Check() else changed() end
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
  cancelLock()
  ahOpen = false
  gen = gen + 1
  plan = nil
  if target then set("closed", "Open the Auction House to buy.") end
end)

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
  onCommodityResults(itemID)
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
  onItemResults(itemKey)
end)

ns.On("COMMODITY_PRICE_UPDATED", function(_, totalPrice)
  if Buyer.state ~= "locking" or not plan then return end
  local total = tonumber(totalPrice)
  if not total or total <= 0 or total > plan.total or total > plan.quantity * target.maxUnitPrice then
    cancelLock()
    return recheck(string.format("The game asked %s, more than the check showed: cancelled, nothing bought.",
      total and ns.Recommend.Money(total) or "?"))
  end
  locked = total
  set("confirm", string.format("Price locked at %s for %d. Click Confirm to buy.", ns.Recommend.Money(total), plan.quantity))
end)

ns.On("COMMODITY_PRICE_UNAVAILABLE", function()
  if Buyer.state ~= "locking" then return end
  cancelLock()
  recheck("Those listings are gone.")
end)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
  if Buyer.state ~= "buying" or not plan or plan.kind ~= "commodity" then return end
  locked = nil
  purchased(plan.quantity)
end)

ns.On("COMMODITY_PURCHASE_FAILED", function()
  if Buyer.state ~= "buying" then return end
  locked = nil
  recheck("The purchase failed.")
end)

ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionID)
  if Buyer.state ~= "buying" or not plan or plan.kind ~= "item" or auctionID ~= plan.auctionID then return end
  purchased(plan.quantity)
end)

ns.On("UI_ERROR_MESSAGE", function(_, message)
  if Buyer.state ~= "buying" and Buyer.state ~= "locking" then return end
  cancelLock()
  local note = "The auction house said: " .. tostring(message)
  set("error", note)
  after(0.5, gen, function() recheck(note) end)
end)
