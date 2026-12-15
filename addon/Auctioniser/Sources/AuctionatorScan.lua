-- Every listing on the auction house, from Auctionator's Full Scan.
--
-- When an Auctionator Full Scan finishes, Auctionator fires FullScan.Events.ScanComplete on its
-- EventBus with the raw scan: one entry per auction, holding the C_AuctionHouse.GetReplicateItemInfo
-- (or classic GetAuctionItemInfo) results: [1] name, [3] count, [4] quality, [10] buyout for the
-- whole auction (0 = bid only), [14] owner, [17] itemID. Other Forever addons read it the same way.
--
-- We never touch the auction house ourselves: we only summarise what Auctionator already scanned.
-- Per item we keep the price "ladder": quantity and number of auctions at each unit price, cheapest
-- first. That's what the website needs to work out what it costs to buy up to a price (flipping).
local _, ns = ...

local Scan = {}
ns.AuctionatorScan = Scan

Scan.MAX_LEVELS = 30          -- price levels kept per item (the cheapest ones)
Scan.HISTORY_BATCH = 200      -- items whose history is read per frame after a scan

-- Goblin towns share the neutral auction house (15% cut). Zone names are only known in English;
-- elsewhere the faction house is assumed.
local NEUTRAL_TOWNS = { ["Booty Bay"] = true, ["Gadgetzan"] = true, ["Everlook"] = true }
local atNeutral = false

ns.On("AUCTION_HOUSE_SHOW", function()
  local zone = GetRealZoneText and GetRealZoneText() or ""
  local sub = GetSubZoneText and GetSubZoneText() or ""
  atNeutral = NEUTRAL_TOWNS[zone] or NEUTRAL_TOWNS[sub] or false
end)

-- The auction house the player is standing at: "<realm>-<faction>" or "<realm>-Neutral".
function ns.HouseKey()
  if atNeutral then return ns.GetRealm() .. "-Neutral" end
  return ns.ServerKey()
end

-- Names of this account's characters on the current realm: their auctions aren't for buying.
local function ownNames()
  local names, realm = {}, ns.GetRealm()
  for _, c in pairs(ns.db.characters) do
    if c.realm == realm and c.name then names[c.name] = true end
  end
  names[UnitName("player")] = true
  return names
end

local function encodeLadder(levels)
  local list = {}
  for price, l in pairs(levels) do list[#list + 1] = { price = price, quantity = l.quantity, auctions = l.auctions } end
  table.sort(list, function(a, b) return a.price < b.price end)
  local parts = {}
  for i = 1, math.min(#list, Scan.MAX_LEVELS) do
    local l = list[i]
    parts[i] = string.format("%d:%d:%d", l.price, l.quantity, l.auctions)
  end
  return table.concat(parts, ","), #list
end

-- Item details for scanned items: full details when the client has them, else what the scan says.
local function noteItem(itemKey, itemID, name, quality)
  if ns.db.items[itemKey] then return end
  local info = ns.GetItemInfo(itemID)
  if info then
    ns.NoteItem(itemKey, nil, itemID)
  elseif type(name) == "string" and name ~= "" then
    ns.db.items[itemKey] = { name = name, quality = quality }
  end
end

-- Summarise a raw scan into { [itemKey] = { ladder, quantity, auctions, sellers, own } }.
function Scan.Summarise(rawScan)
  local own = ownNames()
  local byItem = {}
  local total = 0
  for _, entry in ipairs(rawScan) do
    local info = type(entry) == "table" and (entry.replicateInfo or entry.auctionInfo)
    local itemID = info and tonumber(info[17])
    local count = info and tonumber(info[3])
    if itemID and itemID > 0 and count and count > 0 then
      local itemKey = ns.ItemKeyFor(entry.itemLink, itemID)
      local item = byItem[itemKey]
      if not item then
        item = { levels = {}, quantity = 0, auctions = 0, own = 0, sellers = {}, itemID = itemID, name = info[1], quality = info[4] }
        byItem[itemKey] = item
      end
      local owner = info[14]
      local buyout = tonumber(info[10]) or 0
      total = total + 1
      if type(owner) == "string" and own[owner] then
        item.own = item.own + count
      elseif buyout > 0 then
        local unit = math.floor(buyout / count + 0.5)
        local level = item.levels[unit]
        if not level then
          level = { quantity = 0, auctions = 0 }
          item.levels[unit] = level
        end
        level.quantity = level.quantity + count
        level.auctions = level.auctions + 1
        item.quantity = item.quantity + count
        item.auctions = item.auctions + 1
        if type(owner) == "string" and owner ~= "" then item.sellers[owner] = true end
      end
    end
  end

  local items = {}
  for itemKey, item in pairs(byItem) do
    local ladder, levelCount = encodeLadder(item.levels)
    local sellers = 0
    for _ in pairs(item.sellers) do sellers = sellers + 1 end
    local out = {
      ladder = ladder ~= "" and ladder or nil,
      quantity = item.quantity,
      auctions = item.auctions,
      sellers = sellers > 0 and sellers or nil,
      own = item.own > 0 and item.own or nil,
    }
    if levelCount > Scan.MAX_LEVELS then out.levels = levelCount end
    items[itemKey] = out
    noteItem(itemKey, item.itemID, item.name, item.quality)
  end
  return items, total
end

-- Read Auctionator's price history for the scanned items, a batch per frame (thousands of items
-- in one go would stall the game for a moment).
local function readHistories(listings)
  local keys = {}
  for itemKey in pairs(listings.items) do keys[#keys + 1] = itemKey end
  table.sort(keys)
  local i = 1
  local function step()
    local last = math.min(i + Scan.HISTORY_BATCH - 1, #keys)
    for j = i, last do
      local itemKey = keys[j]
      local info = ns.db.items[itemKey]
      listings.items[itemKey].history = ns.Auctionator.History((info and info.link) or ns.ItemIDFromKey(itemKey))
    end
    i = last + 1
    if i <= #keys then
      ns.After(0, step)
    elseif ns.Panel then
      ns.Panel.OnScanRecorded()
    end
  end
  if #keys > 0 then step() end
end

function Scan.OnFullScan(rawScan)
  if type(rawScan) ~= "table" or not ns.db then return end
  local items, total = Scan.Summarise(rawScan)
  if total == 0 then return end
  local houseKey = ns.HouseKey()
  ns.db.market.auctionator = ns.db.market.auctionator or {}
  local market = ns.db.market.auctionator[houseKey]
  if not market then
    market = { prices = {} }
    ns.db.market.auctionator[houseKey] = market
  end
  market.scanDay0 = ns.Auctionator.ScanDay0()
  market.listings = { scannedAt = ns.Now(), auctions = total, items = items }
  readHistories(market.listings)
  local n = 0
  for _ in pairs(items) do n = n + 1 end
  ns.Print(string.format("recorded a full scan: %d auctions of %d items. Type /aucz for recommendations.", total, n))
end

-- Listen to Auctionator's EventBus once everything has loaded.
ns.OnReady(function()
  local a = Auctionator
  if type(a) ~= "table" or type(a.EventBus) ~= "table" or type(a.EventBus.Register) ~= "function" then return end
  local events = type(a.FullScan) == "table" and a.FullScan.Events
  local complete = type(events) == "table" and events.ScanComplete
  if not complete then return end
  local listener = {}
  function listener:ReceiveEvent(event, rawScan)
    if event ~= complete then return end
    local ok, err = pcall(Scan.OnFullScan, rawScan)
    if not ok then geterrorhandler()(err) end
  end
  pcall(a.EventBus.Register, a.EventBus, listener, { complete })
end)
