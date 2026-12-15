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

local function mainGame(savedDB, apiKind)
  return W.newGame({
    api = apiKind or "modern",
    savedDB = savedDB,
    player = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1234567 },
    items = ITEMS,
    uncached = { [8846] = true },
    prices = PRICES,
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
  g.slash("")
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
