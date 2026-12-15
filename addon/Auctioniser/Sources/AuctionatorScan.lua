-- Every listing on the auction house, from Auctionator's Full Scan.
--
-- When an Auctionator Full Scan finishes, Auctionator fires FullScan.Events.ScanComplete on its
-- EventBus with the raw scan: one entry per auction, holding the C_AuctionHouse.GetReplicateItemInfo
-- (or classic GetAuctionItemInfo) results: [1] name, [3] count, [4] quality, [10] buyout for the
-- whole auction (0 = bid only), [14] owner, [17] itemID. Other Forever addons read it the same way.
--
-- We don't scan the auction house ourselves: we only summarise what Auctionator already scanned.
-- A big auction house has well over 100,000 auctions, so the work is spread over frames (one
-- frame doing it all would be stopped by the game for running too long).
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
    parts[i] = string.format("%.0f:%d:%d", l.price, l.quantity, l.auctions)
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
    ns.Yield()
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
    ns.Yield()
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

-- Auctionator's price history for each scanned item.
local function readHistories(items)
  local keys = {}
  for itemKey in pairs(items) do keys[#keys + 1] = itemKey end
  table.sort(keys)
  for _, itemKey in ipairs(keys) do
    ns.Yield()
    local info = ns.db.items[itemKey]
    items[itemKey].history = ns.Auctionator.History((info and info.link) or ns.ItemIDFromKey(itemKey))
  end
end

-- What the first entry of a scan looks like, for when nothing in it could be read.
local function describe(rawScan)
  local entry = rawScan[1]
  if type(entry) ~= "table" then return "first entry: " .. type(entry) end
  local keys = {}
  for k in pairs(entry) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  local info = entry.replicateInfo or entry.auctionInfo
  return string.format("first entry has %s; count %s, buyout %s, itemID %s", table.concat(keys, ", "),
    tostring(info and info[3]), tostring(info and info[10]), tostring(info and info[17]))
end

-- A scan that couldn't be recorded is kept (in memory, this session only) for /aucz rescan.
Scan.failed = nil
Scan.busy = false

function Scan.HasFailed()
  return Scan.failed ~= nil
end

-- Summarise a raw scan over several frames and store it for the auction house it came from.
function Scan.Record(rawScan, houseKey, scannedAt)
  Scan.busy = true
  Scan.failed = nil
  ns.Print(string.format("reading Auctionator's full scan (%d auctions)...", #rawScan))
  ns.StartJob("scan", function()
    local items, total = Scan.Summarise(rawScan)
    if total == 0 then return { total = 0 } end
    readHistories(items)
    local n = 0
    for _ in pairs(items) do n = n + 1 end
    ns.db.market.auctionator = ns.db.market.auctionator or {}
    local market = ns.db.market.auctionator[houseKey]
    if not market then
      market = { prices = {} }
      ns.db.market.auctionator[houseKey] = market
    end
    market.scanDay0 = ns.Auctionator.ScanDay0()
    market.listings = { scannedAt = scannedAt, auctions = total, items = items }
    return { total = total, items = n }
  end, function(result, err)
    Scan.busy = false
    if not result then
      Scan.failed = { raw = rawScan, house = houseKey, at = scannedAt }
      ns.ReportError("couldn't record the full scan", err)
      ns.Print("Type /aucz rescan to try again without another scan.")
    elseif result.total == 0 then
      Scan.failed = { raw = rawScan, house = houseKey, at = scannedAt }
      ns.Print("|cffff5050no auctions could be read from Auctionator's full scan.|r Please report this with: " .. describe(rawScan))
    else
      ns.Print(string.format("recorded a full scan: %d auctions of %d items. Type /aucz for recommendations.", result.total, result.items))
      if ns.Panel then ns.Panel.OnScanRecorded() end
    end
  end)
end

function Scan.OnFullScan(rawScan)
  if type(rawScan) ~= "table" or not ns.db then return end
  Scan.Record(rawScan, ns.HouseKey(), ns.Now())
end

-- /aucz rescan: record a scan that failed again (e.g. after a fix), without waiting for another.
function Scan.Retry()
  local f = Scan.failed
  if not f then return false end
  Scan.Record(f.raw, f.house, f.at)
  return true
end

---------------------------------------------------------------------------
-- Auctionator's two kinds of Full Scan (modern auction house). Its Full Scan button runs the
-- "summary" scan unless its REPLICATE_SCAN option is on (Options > Advanced: "Use alternate
-- slower scan mode by default"), and that option is off by default. A summary scan only has each
-- item's lowest price and total quantity; flipping needs every listing, which only the
-- "replicate" scan gives. So when a summary scan finishes we say how to switch, and
-- /aucz replicate switches it when the player asks.
---------------------------------------------------------------------------
local function replicateOption()
  local config = type(Auctionator) == "table" and Auctionator.Config
  local options = type(config) == "table" and config.Options
  local key = type(options) == "table" and options.REPLICATE_SCAN
  if not key or type(config.Get) ~= "function" then return nil end
  return config, key
end

-- true / false, or nil when this Auctionator has no such option (e.g. the classic auction house,
-- whose Full Scan always lists every auction).
function Scan.ReplicateMode()
  local config, key = replicateOption()
  if not config then return nil end
  local ok, on = pcall(config.Get, key)
  if not ok then return nil end
  return on and true or false
end

function Scan.SetReplicateMode(on)
  local config, key = replicateOption()
  if not config or type(config.Set) ~= "function" then return false end
  return (pcall(config.Set, key, on and true or false))
end

Scan.SWITCH_HELP = "Type /aucz replicate to switch it (or in Auctionator's options: Advanced, "
  .. "\"Use alternate slower scan mode by default\"), then run Full Scan again."

function Scan.OnSummaryScan()
  ns.Print("Auctionator ran a |cffffff00summary|r scan, which only has each item's lowest price. "
    .. "Recommendations need its |cffffff00replicate|r scan, which lists every auction. " .. Scan.SWITCH_HELP)
end

-- Listen to Auctionator's EventBus once everything has loaded.
ns.OnReady(function()
  local a = Auctionator
  if type(a) ~= "table" or type(a.EventBus) ~= "table" or type(a.EventBus.Register) ~= "function" then return end
  local events = type(a.FullScan) == "table" and a.FullScan.Events
  local complete = type(events) == "table" and events.ScanComplete
  if not complete then return end
  local incremental = type(a.IncrementalScan) == "table" and type(a.IncrementalScan.Events) == "table"
    and a.IncrementalScan.Events.ScanComplete
  local listener = {}
  function listener:ReceiveEvent(event, rawScan)
    local ok, err = true, nil
    if event == complete then
      ok, err = pcall(Scan.OnFullScan, rawScan)
    elseif incremental and event == incremental then
      ok, err = pcall(Scan.OnSummaryScan)
    end
    if not ok then ns.ReportError("couldn't record the full scan", err) end
  end
  local ok, err = pcall(a.EventBus.Register, a.EventBus, listener, incremental and { complete, incremental } or { complete })
  if ok then
    Scan.listening = true
  else
    ns.ReportError("couldn't listen for Auctionator's full scans", err)
  end
end)
