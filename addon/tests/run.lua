-- Addon tests, run from the repo root:  lua5.1 addon/tests/run.lua [--update]
-- Plays sessions against a simulated client (wowmock.lua) and checks AuctioniserDB.
-- The main scenario's saved file is compared with fixtures/export-v1-addon-sim.lua,
-- which the website's tests also load: that's the addon <-> site contract check.
-- --update rewrites that fixture.
package.path = "addon/tests/?.lua;" .. package.path
local W = require("wowmock")

local GOLDEN = "fixtures/export-v1-addon-sim.lua"
local update = arg[1] == "--update"

local failures, passed = 0, 0
local current = ""
local function check(cond, msg)
  if cond then
    passed = passed + 1
  else
    failures = failures + 1
    io.stderr:write(string.format("FAIL [%s] %s\n", current, msg))
  end
end
local function eq(actual, expected, msg)
  check(actual == expected, string.format("%s: expected %s, got %s", msg, tostring(expected), tostring(actual)))
end
local function scenario(name, fn)
  current = name
  local ok, err = pcall(fn)
  if not ok then
    failures = failures + 1
    io.stderr:write(string.format("ERROR [%s] %s\n", name, tostring(err)))
  end
end
local function noErrors(g)
  eq(#g.errors, 0, "addon errors: " .. table.concat(g.errors, " | "))
end
local function count(list, itemKey)
  local n = 0
  for _, e in ipairs(list or {}) do if e.itemKey == itemKey then n = n + e.count end end
  return n
end

-- Shared item data ---------------------------------------------------------
local ITEMS = {
  ["2589"] = { name = "Linen Cloth", quality = 1, itemLevel = 5, requiredLevel = 0, maxStack = 20, sellPrice = 13, classID = 7, subclassID = 5, bindType = 0, icon = 132889 },
  ["14047"] = { name = "Runecloth", quality = 1, itemLevel = 50, requiredLevel = 0, maxStack = 20, sellPrice = 400, classID = 7, subclassID = 5, bindType = 0, icon = 132903 },
  ["8846"] = { name = "Gromsblood", quality = 1, itemLevel = 45, requiredLevel = 0, maxStack = 20, sellPrice = 250, classID = 7, subclassID = 9, bindType = 0, icon = 134197 },
  ["15215:1027"] = { name = "Mighty Rod of the Owl", quality = 2, itemLevel = 58, requiredLevel = 53, maxStack = 1, sellPrice = 9847, classID = 2, subclassID = 19, bindType = 2, icon = 135474 },
  ["6948"] = { name = "Hearthstone", quality = 1, itemLevel = 1, requiredLevel = 0, maxStack = 1, sellPrice = 0, classID = 15, subclassID = 0, bindType = 1, icon = 134414 },
  ["4338"] = { name = "Mageweave Cloth", quality = 1, itemLevel = 40, requiredLevel = 0, maxStack = 20, sellPrice = 250, classID = 7, subclassID = 5, bindType = 0, icon = 132892 },
  ["13468"] = { name = "Black Lotus", quality = 2, itemLevel = 60, requiredLevel = 0, maxStack = 20, sellPrice = 1000, classID = 7, subclassID = 9, bindType = 0, icon = 134215 },
}
local L = {
  linen = W.link(2589, "Linen Cloth"),
  rune = W.link(14047, "Runecloth"),
  grom = W.link(8846, "Gromsblood"),
  rod = W.link(15215, "Mighty Rod of the Owl", 2, 1027),
  hearth = W.link(6948, "Hearthstone"),
  mage = W.link(4338, "Mageweave Cloth"),
}
-- Auctionator: { lowest buyout, age in days, exact? }
local PRICES = {
  ["2589"] = { 180, 0 },
  ["14047"] = { 1795, 1 },
  ["8846"] = { 1520, 6 },
  ["15215"] = { 139900.4, 3 }, -- only the base item: the "of the Owl" variant falls back to this
  ["4338"] = { 1100, 2 },
}
-- Auctionator's daily history: { day, lowest, available }. Day 4001 is "today" for SCAN_DAY_0.
local SCAN_DAY_0 = 1420070400
local HISTORY = {
  ["2589"] = { { 4001, 180, 50 }, { 4000, 190, 80 }, { 3999, 210, 65 } },
  ["14047"] = { { 3999, 1700 }, { 4000, 1795, 25 } },
  ["13468"] = { { 4001, 1000000, 1 } },
}
-- One Full Scan: { itemID, count, buyout (whole auction), owner, name, quality }
local SCAN = {
  { itemID = 2589, count = 20, buyout = 3600, owner = "Bob", name = "Linen Cloth" },
  { itemID = 2589, count = 20, buyout = 3600, owner = "Bob", name = "Linen Cloth" },
  { itemID = 2589, count = 10, buyout = 2000, owner = "Cat", name = "Linen Cloth" },
  { itemID = 2589, count = 20, buyout = 4000, owner = "Thandrel", name = "Linen Cloth" }, -- ours
  { itemID = 2589, count = 20, buyout = 4000, owner = "Mulebank", name = "Linen Cloth" }, -- an alt's
  { itemID = 2589, count = 5, buyout = 0, owner = "Dan", name = "Linen Cloth" },          -- bid only
  { itemID = 14047, count = 20, buyout = 35900, owner = "Eve", name = "Runecloth" },
  { itemID = 14047, count = 5, buyout = 9500, owner = "Eve", name = "Runecloth" },
  { itemID = 13468, count = 1, buyout = 900000, owner = "Fay", name = "Black Lotus", quality = 2 },
  { itemID = 12363, count = 1, buyout = 150000, name = "Arcane Crystal", quality = 2 },      -- not cached, owner unknown
}

local function mainGame(savedDB, apiKind)
  return W.newGame({
    api = apiKind or "modern",
    savedDB = savedDB,
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1234567 },
    items = ITEMS,
    uncached = { [8846] = true },
    prices = PRICES,
    history = HISTORY,
    scanDay0 = SCAN_DAY_0,
    bags = {
      [0] = { size = 16, [1] = { itemID = 2589, count = 20, link = L.linen }, [2] = { itemID = 2589, count = 7, link = L.linen },
        [3] = { itemID = 15215, count = 1, link = L.rod }, [4] = { itemID = 6948, count = 1, link = L.hearth, bound = true } },
      [1] = { size = 10, [5] = { itemID = 14047, count = 15, link = L.rune }, [6] = { itemID = 8846, count = 3, link = L.grom } },
      -- bank (modern tabs 6 and 7; legacy uses -1 and 5..10)
      [6] = { size = 98, [1] = { itemID = 14047, count = 20, link = L.rune } },
      [7] = { size = 98, [10] = { itemID = 8846, count = 12, link = L.grom } },
      [-1] = { size = 24, [1] = { itemID = 14047, count = 20, link = L.rune } },
    },
    mail = { { { link = L.mage, itemID = 4338, count = 5 } }, {} },
    owned = {
      { link = L.grom, itemID = 8846, count = 5, bid = 5000, buyout = 6000, timeLeft = 3 },
      { link = L.linen, itemID = 2589, count = 20, bid = 3000, buyout = 4000, timeLeft = 2, status = 1 }, -- sold
    },
  })
end

-- Scenario 1: a full session, then an alt's session, saved like the client would.
local finalDB
scenario("main session + alt session (modern API)", function()
  local g = mainGame(nil)
  g.login()
  local db = g.env.AuctioniserDB
  eq(db.schemaVersion, 1, "schema version")
  local c = db.characters["Thandrel-Stonemere"]
  check(c ~= nil, "character created")
  eq(c.level, 60, "level")
  eq(c.money, 1234567, "money")
  eq(count(c.locations.bags.items, "2589"), 27, "linen in bags (two stacks)")
  eq(#c.locations.bags.items, 6, "one entry per bag slot")
  eq(count(c.locations.bags.items, "15215:1027"), 1, "random-suffix itemKey")
  check(c.locations.bank == nil, "bank not readable before it is opened")

  -- Gromsblood wasn't cached: requested, then filled in when the data arrives.
  check(db.items["8846"] == nil, "uncached item not yet known")
  check(g.requested[8846], "uncached item requested")
  g.runTimers()
  eq(db.items["8846"] and db.items["8846"].name, "Gromsblood", "item filled after GET_ITEM_INFO_RECEIVED")
  check(db.items["6948"].vendorPrice == nil, "unsellable item has no vendorPrice")
  eq(db.items["15215:1027"].name, "Mighty Rod of the Owl", "suffix item info")

  -- Bank
  g.advance(60)
  g.fire("BANKFRAME_OPENED")
  g.runTimers()
  g.fire("BANKFRAME_CLOSED")
  eq(count(c.locations.bank.items, "14047"), 20, "runecloth in bank")
  eq(count(c.locations.bank.items, "8846"), 12, "gromsblood in second bank tab")
  eq(count(c.locations.bank.items, "2589"), 0, "bags not counted as bank")
  -- After the bank closes, bag updates don't overwrite bank data.
  local bankAt = c.locations.bank.updatedAt
  g.advance(60)
  g.fire("BAG_UPDATE_DELAYED")
  eq(c.locations.bank.updatedAt, bankAt, "bank untouched while closed")

  -- Mail
  g.fire("MAIL_SHOW")
  g.fire("MAIL_INBOX_UPDATE")
  g.fire("MAIL_CLOSED")
  eq(count(c.locations.mail.items, "4338"), 5, "mail attachment")

  -- Auction house: own auctions, sold ones skipped
  g.fire("AUCTION_HOUSE_SHOW")
  check(g.ownedQueried, "owned auctions requested")
  g.fire("OWNED_AUCTIONS_UPDATED")
  eq(#c.auctions.items, 1, "one active auction")
  eq(c.auctions.items[1].buyout, 6000, "auction buyout")

  -- Auctionator Full Scan: every listing, summarised per item
  db.characters["Mulebank-Stonemere"] = { name = "Mulebank", realm = "Stonemere", locations = {} } -- an alt seen earlier
  g.fullScan(SCAN)
  g.runTimers()
  db.characters["Mulebank-Stonemere"] = nil
  local scan = db.market.auctionator["Stonemere-Alliance"].listings
  check(scan ~= nil, "full scan stored for this auction house")
  eq(scan.scannedAt, g.now, "scan time")
  eq(scan.auctions, 10, "auctions counted")
  local linen = scan.items["2589"]
  eq(linen.ladder, "180:40:2,200:10:1", "ladder: unit price, quantity, auctions; cheapest first")
  eq(linen.quantity, 50, "buyable quantity excludes own and bid-only auctions")
  eq(linen.own, 40, "own and alts' auctions counted apart")
  eq(linen.sellers, 2, "distinct other sellers")
  eq(scan.items["14047"].ladder, "1795:20:1,1900:5:1", "unit price from stack buyout")
  eq(scan.items["12363"].sellers, nil, "unknown owners not counted")
  eq(linen.history, "4001:180:50,4000:190:80,3999:210:65", "history read after the scan, newest first")
  eq(scan.items["14047"].history, "4000:1795:25,3999:1700", "history without available")
  eq(db.items["13468"].vendorPrice, 1000, "scanned item: full details when cached")
  eq(db.items["12363"].name, "Arcane Crystal", "scanned item: name from the scan when not cached")
  eq(db.market.auctionator["Stonemere-Alliance"].scanDay0, SCAN_DAY_0, "Auctionator's day 0 recorded")

  -- Combat: bag changes wait until combat ends
  g.inCombat = true
  g.bags[0][1] = nil
  g.fire("BAG_UPDATE_DELAYED")
  eq(count(c.locations.bags.items, "2589"), 27, "no scan in combat")
  g.inCombat = false
  g.fire("PLAYER_REGEN_ENABLED")
  eq(count(c.locations.bags.items, "2589"), 7, "rescanned after combat")

  g.advance(60)
  db = g.logout()
  noErrors(g)
  local m = db.market.auctionator["Stonemere-Alliance"]
  check(m ~= nil, "prices stored for this auction house")
  eq(m.prices["14047"].minBuyout, 1795, "lowest buyout")
  eq(m.prices["14047"].ageDays, 1, "price age")
  eq(m.prices["14047"].exact, nil, "exact prices aren't flagged")
  eq(m.prices["2589"].ageDays, 0, "age 0 (seen today) kept")
  eq(m.prices["15215:1027"].minBuyout, 139900, "prices rounded to whole copper")
  eq(m.prices["15215:1027"].exact, false, "fallback to base item's price is flagged")
  eq(m.prices["4338"].minBuyout, 1100, "mail items priced too")
  check(m.prices["6948"] == nil, "no price, no entry")
  eq(m.addonVersion, "10.0.0", "Auctionator version recorded")
  eq(m.prices["2589"].history, "4001:180:50,4000:190:80,3999:210:65", "held items get history too")
  check(m.listings ~= nil and m.listings.items["13468"] ~= nil, "full scan kept when prices refresh")
  check(db.items["13468"] ~= nil, "scanned items not pruned")
  check(db.market.auctioneer == nil, "no Auctioneer data")
  eq(db.client.interfaceVersion, 16001, "interface version")
  eq(db.exportedAt, g.now, "exportedAt set at logout")

  -- Next session: the alt (a bank character) logs in on the same account.
  local saved = W.copy(db)
  local alt = W.newGame({
    savedDB = saved,
    now = g.now + 3600,
    player = { name = "Mulebank", realm = "Stonemere", faction = "Alliance", class = "WARRIOR", level = 5, money = 5000 },
    items = ITEMS,
    prices = PRICES,
    history = HISTORY,
    scanDay0 = SCAN_DAY_0,
    bags = { [0] = { size = 16, [1] = { itemID = 4338, count = 18, link = L.mage } },
      [6] = { size = 98, [1] = { itemID = 2589, count = 20, link = L.linen } } },
  })
  alt.login()
  alt.fire("BANKFRAME_OPENED")
  alt.runTimers()
  alt.fire("BANKFRAME_CLOSED")
  finalDB = alt.logout()
  noErrors(alt)
  check(finalDB.characters["Thandrel-Stonemere"] ~= nil, "main character kept")
  eq(count(finalDB.characters["Mulebank-Stonemere"].locations.bank.items, "2589"), 20, "alt bank")
  eq(finalDB.market.auctionator["Stonemere-Alliance"].prices["2589"].minBuyout, 180, "prices cover all characters on the AH")
end)

-- Neutral auction house: its scan is kept apart from the faction house's.
scenario("neutral auction house", function()
  local g = W.newGame({
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1 },
    items = ITEMS, prices = PRICES, zone = { "Stranglethorn Vale", "Booty Bay" },
  })
  g.login()
  g.fire("AUCTION_HOUSE_SHOW")
  g.fullScan({ SCAN[1] })
  g.runTimers()
  local db = g.logout()
  noErrors(g)
  check(db.market.auctionator["Stonemere-Neutral"].listings.items["2589"] ~= nil, "neutral scan under <realm>-Neutral")
  check(db.market.auctionator["Stonemere-Alliance"].listings == nil, "faction house untouched")
end)

-- Only the cheapest price levels are kept; the total number is recorded.
scenario("long ladders are capped", function()
  local g = W.newGame({
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1 },
    items = ITEMS, prices = PRICES,
  })
  g.login()
  local auctions = {}
  for i = 1, 35 do auctions[i] = { itemID = 2589, count = 1, buyout = 100 + i, owner = "X" } end
  g.fullScan(auctions)
  g.runTimers()
  local item = g.env.AuctioniserDB.market.auctionator["Stonemere-Alliance"].listings.items["2589"]
  local n = select(2, item.ladder:gsub(",", ",")) + 1
  eq(n, 30, "levels kept")
  eq(item.levels, 35, "levels in total")
  eq(item.quantity, 35, "quantity covers every level")
  check(item.ladder:match("^101:1:1,") ~= nil, "cheapest first")
  noErrors(g)
end)

-- A big scan is read over several frames, and says so in chat.
scenario("big full scan is spread over frames", function()
  local g = W.newGame({
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1 },
    items = ITEMS, prices = PRICES,
  })
  g.login()
  local auctions = {}
  for i = 1, 3000 do auctions[i] = { itemID = 2589 + (i % 50), count = 1 + (i % 5), buyout = 1000 + i, owner = "X" .. (i % 7) } end
  g.printed = {}
  g.fullScan(auctions)
  check((g.printed[1] or ""):find("reading Auctionator's full scan (3000 auctions)", 1, true) ~= nil, "says it's reading: " .. tostring(g.printed[1]))
  local market = g.env.AuctioniserDB.market.auctionator and g.env.AuctioniserDB.market.auctionator["Stonemere-Alliance"]
  check(market == nil or market.listings == nil, "not stored in the same frame")
  local frames = 0
  while #g.timers > 0 and frames < 1000 do
    frames = frames + 1
    local pending = g.timers
    g.timers = {}
    for _, tm in ipairs(pending) do tm.fn() end
  end
  check(frames >= 10, "took several frames: " .. frames)
  local listings = g.env.AuctioniserDB.market.auctionator["Stonemere-Alliance"].listings
  eq(listings.auctions, 3000, "every auction counted")
  check(g.printed[#g.printed]:find("recorded a full scan: 3000 auctions of 50 items", 1, true) ~= nil, "then says it's done: " .. g.printed[#g.printed])
  noErrors(g)
end)

-- An error while recording a scan is said in chat (the game hides Lua errors by default), and
-- /aucz rescan records the same scan again.
scenario("failed full scan is reported and can be retried", function()
  local g = W.newGame({
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1 },
    items = ITEMS, prices = PRICES,
  })
  g.login()
  local itemKeyFor = g.ns.ItemKeyFor
  g.ns.ItemKeyFor = function() error("boom") end
  g.printed = {}
  g.fullScan({ SCAN[1] })
  g.runTimers()
  eq(#g.errors, 1, "error passed to the error handler")
  local said = table.concat(g.printed, "\n")
  check(said:find("couldn't record the full scan:", 1, true) ~= nil and said:find("boom", 1, true) ~= nil, "error said in chat: " .. said)
  check(said:find("/aucz rescan", 1, true) ~= nil, "suggests /aucz rescan")
  g.printed = {}
  g.slash("status")
  check(table.concat(g.printed, "\n"):find("couldn't be recorded", 1, true) ~= nil, "status mentions it")
  g.ns.ItemKeyFor = itemKeyFor
  g.errors = {}
  g.printed = {}
  g.slash("rescan")
  g.runTimers()
  check(g.env.AuctioniserDB.market.auctionator["Stonemere-Alliance"].listings.items["2589"] ~= nil, "recorded on retry")
  check(g.printed[#g.printed]:find("recorded a full scan", 1, true) ~= nil, "says so")
  g.printed = {}
  g.slash("rescan")
  check(g.printed[1]:find("no failed full scan", 1, true) ~= nil, "nothing left to retry")
  noErrors(g)
end)

-- Auctionator's Full Scan button runs a summary scan unless its replicate option is on. A summary
-- scan has no listings: we say so and how to switch, and /aucz replicate switches when asked.
scenario("summary-mode full scan explains how to switch", function()
  local g = W.newGame({
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1 },
    items = ITEMS, prices = PRICES,
  })
  g.login()
  g.printed = {}
  g.summaryScan()
  g.runTimers()
  local said = table.concat(g.printed, "\n")
  check(said:find("summary", 1, true) ~= nil and said:find("/aucz replicate", 1, true) ~= nil, "explains the summary scan: " .. said)
  local market = g.env.AuctioniserDB.market.auctionator and g.env.AuctioniserDB.market.auctionator["Stonemere-Alliance"]
  check(market == nil or market.listings == nil, "nothing recorded from a summary scan")
  g.printed = {}
  g.slash("status")
  check(table.concat(g.printed, "\n"):find("summary mode", 1, true) ~= nil, "status shows the scan mode")
  eq(g.auctionatorConfig.replicate_scan_3, false, "Auctionator's setting untouched until asked")
  g.printed = {}
  g.slash("replicate")
  eq(g.auctionatorConfig.replicate_scan_3, true, "/aucz replicate turns on the replicate scan")
  check(g.printed[1]:find("replicate mode", 1, true) ~= nil, "says so: " .. g.printed[1])
  g.printed = {}
  g.slash("status")
  check(table.concat(g.printed, "\n"):find("replicate mode (lists every auction)", 1, true) ~= nil, "status shows replicate")
  g.slash("replicate off")
  eq(g.auctionatorConfig.replicate_scan_3, false, "/aucz replicate off undoes it")
  noErrors(g)
end)

-- A scan in a shape we can't read says what it looked like, so it can be reported.
scenario("unreadable full scan is described", function()
  local g = W.newGame({
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1 },
    items = ITEMS, prices = PRICES,
  })
  g.login()
  g.printed = {}
  g.fullScan({ { itemID = 2589, count = 0, buyout = 100 } })
  g.runTimers()
  local said = table.concat(g.printed, "\n")
  check(said:find("no auctions could be read", 1, true) ~= nil, "says nothing could be read: " .. said)
  check(said:find("first entry has replicateInfo", 1, true) ~= nil, "describes the first entry")
  noErrors(g)
end)

-- Scenario 2: items nobody holds any more are pruned from the export.
scenario("pruning", function()
  local db = W.copy(finalDB)
  db.items["99999"] = { name = "Gone" }
  local g = mainGame(db)
  g.login()
  local out = g.logout()
  check(out.items["99999"] == nil, "unreferenced item pruned")
  check(out.items["4338"] ~= nil, "alt's item kept")
  noErrors(g)
end)

-- Scenario 3: older client APIs (globals instead of C_Container/C_Item/C_AuctionHouse).
scenario("legacy APIs", function()
  local g = mainGame(nil, "legacy")
  g.login()
  g.fire("BANKFRAME_OPENED")
  g.fire("BANKFRAME_CLOSED")
  g.fire("AUCTION_OWNED_LIST_UPDATE")
  local db = g.logout()
  noErrors(g)
  local c = db.characters["Thandrel-Stonemere"]
  eq(count(c.locations.bags.items, "2589"), 27, "bags via GetContainerItemInfo")
  -- legacy bank = BANK_CONTAINER (-1, 20 Runecloth) + bank bags 5..10 (bag 6 holds 20 more)
  eq(count(c.locations.bank.items, "14047"), 40, "bank via BANK_CONTAINER and bank bags")
  eq(count(c.locations.bank.items, "8846"), 12, "bank bag 7")
  eq(count(c.locations.bank.items, "2589"), 0, "bags not counted as bank")
  eq(#c.auctions.items, 1, "owned auctions via GetAuctionItemInfo")
  eq(c.auctions.items[1].bid, 5000, "bid falls back to min bid")
  eq(db.items["2589"].name, "Linen Cloth", "item info via GetItemInfo")
end)

-- Scenario 4: no Auctionator installed; slash commands still work.
scenario("without Auctionator", function()
  local g = W.newGame({
    player = { name = "Vexa", realm = "", faction = "Horde", class = "ROGUE", level = 42, money = 250000 },
    items = ITEMS,
    bags = { [0] = { size = 16, [1] = { itemID = 4338, count = 18, link = L.mage } } },
  })
  g.login()
  g.slash("status")
  g.slash("export")
  g.slash("help")
  local db = g.logout()
  noErrors(g)
  check(db.characters["Vexa-Forever"] ~= nil, "empty realm name falls back to 'Forever'")
  check(next(db.market) == nil, "no market data without Auctionator")
  local text = table.concat(g.printed, "\n")
  check(text:find("Auctionator: not loaded", 1, true) ~= nil, "status mentions missing Auctionator")
  check(text:find("/reload", 1, true) ~= nil, "export explains /reload")
  check(text:find("/aucz status", 1, true) ~= nil, "help lists commands")
end)

-- Scenario 5: an Auctionator that only offers the ...ByItemID functions.
scenario("Auctionator without link functions", function()
  local g = W.newGame({
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1 },
    items = ITEMS,
    prices = PRICES,
    auctionatorIdOnly = true,
    bags = { [0] = { size = 16, [1] = { itemID = 14047, count = 3, link = L.rune } } },
  })
  g.login()
  local db = g.logout()
  noErrors(g)
  eq(db.market.auctionator["Stonemere-Alliance"].prices["14047"].minBuyout, 1795, "priced by item ID")
end)

-- Scenario 6: data saved by addon 0.1.0 (Auctioneer) is dropped on the next refresh.
scenario("old Auctioneer data removed", function()
  local db = W.copy(finalDB)
  db.market.auctioneer = { ["Stonemere-Alliance"] = { prices = { ["2589"] = { marketValue = 1 } } } }
  local g = mainGame(db)
  g.login()
  local out = g.logout()
  noErrors(g)
  check(out.market.auctioneer == nil, "auctioneer section removed")
  check(out.market.auctionator ~= nil, "auctionator section present")
end)

-- Scenario 7: a file from a newer addon version is replaced, not corrupted.
scenario("newer schema", function()
  local g = mainGame({ schemaVersion = 99, characters = { x = 1 } })
  g.login()
  local db = g.logout()
  noErrors(g)
  eq(db.schemaVersion, 1, "reset to current schema")
  check(db.characters.x == nil, "old data dropped")
end)

-- Strategies: the Lua port must match the site's results ----------------------
require("parity")({ check = check, eq = eq, scenario = scenario })

-- In-game panel and buying -----------------------------------------------------
require("panel")({ check = check, eq = eq, scenario = scenario })

-- Golden file ---------------------------------------------------------------
scenario("saved file matches fixture", function()
  local text = W.serialize("AuctioniserDB", finalDB)
  if update then
    local f = assert(io.open(GOLDEN, "w"))
    f:write(text)
    f:close()
    print("Updated " .. GOLDEN)
  else
    local f = io.open(GOLDEN, "r")
    local expected = f and f:read("*a")
    if f then f:close() end
    check(expected == text, GOLDEN .. " is out of date: run `lua5.1 addon/tests/run.lua --update` and review the diff")
  end
end)

print(string.format("%d checks passed, %d failed", passed, failures))
os.exit(failures == 0 and 0 or 1)
