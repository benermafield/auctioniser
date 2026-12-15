-- The in-game panel and buying (ADR-0010), in the simulated client.
local W = require("wowmock")

local BASIC_SCAN = 1765798700
local EDGES_SCAN = 1765800000

local function loadFixture(name)
  local chunk = assert(loadfile("fixtures/" .. name))
  local env = {}
  setfenv(chunk, env)
  chunk()
  return env.AuctioniserDB
end

-- A logged-in game on a fixture's saved data.
local function game(fixture, player, now, extra)
  local opts = {
    savedDB = loadFixture(fixture),
    now = now,
    player = W.copy(player), -- purchases change its money
    items = {},
    prices = {},
    scanDay0 = 1420070400,
  }
  for k, v in pairs(extra or {}) do opts[k] = v end
  local g = W.newGame(opts)
  g.login()
  g.runTimers()
  return g
end

local THANDREL = { name = "Thandrel", realm = "Stonemere", faction = "Alliance", class = "MAGE", level = 60, money = 1234567 }
local KORGA = { name = "Korga", realm = "Duskmoor", faction = "Horde", class = "SHAMAN", level = 52, money = 400000 }

local function rowKeys(g)
  local keys = {}
  for _, row in ipairs(g.ns.Panel.rows) do
    if row:IsShown() and row.rec then keys[#keys + 1] = row.rec.itemKey end
  end
  return table.concat(keys, " ")
end

local function rowFor(g, itemKey)
  for _, row in ipairs(g.ns.Panel.rows) do
    if row:IsShown() and row.rec and row.rec.itemKey == itemKey then return row end
  end
end

local function calls(g, name)
  local out = {}
  for _, c in ipairs(g.ahCalls or {}) do
    if c.name == name then out[#out + 1] = c end
  end
  return out
end

return function(t)
  local check, eq, scenario = t.check, t.eq, t.scenario
  local function noErrors(g) eq(#g.errors, 0, "addon errors: " .. table.concat(g.errors, " | ")) end

  scenario("panel: /aucz opens it and lists the flips", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600)
    g.slash("")
    g.runTimers()
    local P = g.ns.Panel
    check(P.IsShown(), "panel shown")
    eq(rowKeys(g), "12363 13468 8846", "same flips as the site, best first")
    local w = P.widgets
    check(w.strategy:GetText():find("Flipping", 1, true) ~= nil, "strategy shown")
    check(w.house:GetText():find("Stonemere-Alliance", 1, true) ~= nil, "auction house shown")
    local summary = w.summary:GetText()
    check(summary:find("Gold 123g 45s 67c", 1, true) ~= nil, "gold in the summary: " .. summary)
    check(summary:find("Budget", 1, true) ~= nil and summary:find("Planned", 1, true) ~= nil, "budget and plan")
    check(summary:find("Full scan 10 min ago", 1, true) ~= nil, "scan age")
    eq(w.empty:GetText(), "", "no empty-list message")
    local row = rowFor(g, "8846")
    eq(row.cells.quantity:GetText(), "60", "quantity column")
    eq(row.cells.pay:GetText(), "12s", "pay at most column")
    eq(row.cells.sell:GetText(), "14s 79c", "relist column")
    -- Reasons in the tooltip.
    row.scripts.OnEnter(row)
    local text = table.concat(g.env.GameTooltip.lines, "\n")
    check(text:find("Buy 60 at up to 12s each", 1, true) ~= nil, "plan in the tooltip")
    check(text:find("other sellers", 1, true) ~= nil, "warnings in the tooltip")
    row.scripts.OnLeave(row)
    -- Toggle closed.
    g.slash("")
    check(not P.IsShown(), "second /aucz closes it")
    noErrors(g)
  end)

  scenario("panel: clear message without a recent Full Scan, and switching auction house", function()
    local g = game("export-v1-flipping-edges.lua", KORGA, EDGES_SCAN + 600)
    g.slash("")
    g.runTimers()
    local P = g.ns.Panel
    check(P.widgets.house:GetText():find("Duskmoor-Horde", 1, true) ~= nil, "faction house first")
    eq(rowKeys(g), "", "nothing listed")
    check(P.widgets.empty:GetText():find("No Auctionator Full Scan for Duskmoor-Horde", 1, true) ~= nil, "no-scan message")
    check(P.widgets.empty:GetText():find("Full Scan button", 1, true) ~= nil, "says what to do")
    check(P.widgets.empty:GetText():find("summary mode", 1, true) ~= nil, "warns Auctionator is in summary mode")
    g.slash("replicate")
    check(P.widgets.empty:GetText():find("summary mode", 1, true) == nil, "warning gone once switched")
    g.click(P.widgets.house)
    g.runTimers()
    check(P.widgets.house:GetText():find("Duskmoor-Neutral", 1, true) ~= nil, "switched to the neutral house")
    eq(rowKeys(g), "2447 2453 785 3355", "neutral house flips")
    eq(g.env.AuctioniserDB.settings.house, "Duskmoor-Neutral", "house choice remembered")
    -- Much later the scan is too old.
    g.advance(30 * 3600)
    g.click(P.widgets.refresh)
    g.runTimers()
    eq(rowKeys(g), "", "stale scan: nothing listed")
    check(P.widgets.empty:GetText():find("hours old", 1, true) ~= nil, "stale-scan message")
    noErrors(g)
  end)

  scenario("panel: settings pasted from the site", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600)
    g.slash("")
    g.runTimers()
    local P, w = g.ns.Panel, g.ns.Panel.widgets
    g.click(w.settings)
    check(not P.rows[1]:IsVisible(), "list hidden while editing settings")
    check(w.settingsCurrent:GetText():find("the defaults", 1, true) ~= nil, "defaults in use")
    w.editBox:SetText("AUC1:vendor-flip:minProfit=0\n  AUC1:flipping:reservePercent=150,duration=24h,bogus=1  \n\nnot a setting")
    local apply
    for _, c in ipairs(w.editBox:GetParent():GetParent().children) do
      if c.kind == "Button" and c:GetText() == "Apply" then apply = c end
    end
    g.click(apply)
    g.runTimers()
    local settings = g.env.AuctioniserDB.settings
    eq(settings.strategyId, "flipping", "the last line's strategy is chosen")
    eq(settings.params.flipping.reservePercent, 100, "clamped to the site's range")
    eq(settings.params.flipping.duration, "24h", "select value")
    eq(settings.params["vendor-flip"].minProfit, 0, "several strategies in one paste")
    local msg = w.settingsMessage:GetText()
    check(msg:find("Settings applied: Vendor flip, Flipping.", 1, true) ~= nil, "applied message: " .. msg)
    check(msg:find("lowered to 100", 1, true) ~= nil and msg:find("bogus", 1, true) ~= nil, "problems explained")
    check(msg:find("Not an Auctioniser settings string", 1, true) ~= nil, "bad line reported")
    check(w.settingsCurrent:GetText():find("Keep in reserve 100%", 1, true) ~= nil, "settings in use shown")
    eq(w.editBox:GetText(), "", "box cleared")
    -- The list uses them: a 100% reserve leaves no budget.
    g.click(w.settings)
    g.runTimers()
    check(w.notes:GetText():find("Your settings:", 1, true) ~= nil, "custom settings noted above the list")
    eq(g.ns.Panel.state.result.budget.spendable, 0, "budget with a 100% reserve")
    -- Strategy button cycles.
    g.click(w.strategy)
    g.runTimers()
    eq(settings.strategyId, "vendor-flip", "cycled to vendor flip")
    eq(rowKeys(g), "4234", "vendor flips listed")
    -- Defaults again.
    g.click(w.settings)
    for _, c in ipairs(w.editBox:GetParent():GetParent().children) do
      if c.kind == "Button" and c:GetText() == "Use defaults" then g.click(c) end
    end
    eq(settings.params["vendor-flip"], nil, "defaults restored")
    -- Saved with the account's data.
    local saved = g.logout()
    eq(saved.settings.params.flipping.reservePercent, 100, "settings saved in AuctioniserDB")
    noErrors(g)
  end)

  scenario("panel: work is spread over frames", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600)
    local R = g.ns.Recommend
    g.ns.SLICE_STEPS = 2
    g.slash("")
    eq(g.ns.Panel.widgets.summary:GetText(), "Working...", "shows it's working")
    eq(rowKeys(g), "", "no rows yet")
    local frames = 0
    while g.ns.Panel.state.running and frames < 100 do
      frames = frames + 1
      local pending = g.timers
      g.timers = {}
      for _, tm in ipairs(pending) do tm.fn() end
    end
    check(frames >= 3, "took several frames: " .. frames)
    eq(rowKeys(g), "12363 13468 8846", "same result")
    noErrors(g)
  end)

  scenario("panel: refreshes itself after a Full Scan", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600, { items = { ["13468"] = { name = "Black Lotus", quality = 2, maxStack = 20, sellPrice = 1000 } } })
    g.slash("")
    g.runTimers()
    eq(rowKeys(g), "12363 13468 8846", "before")
    g.fire("AUCTION_HOUSE_SHOW")
    g.fullScan({ { itemID = 13468, count = 1, buyout = 50000, owner = "Fay", name = "Black Lotus" } })
    g.runTimers()
    eq(rowKeys(g), "", "the new scan replaced the old one")
    check(g.ns.Panel.widgets.summary:GetText():find("Full scan just now", 1, true) ~= nil, "new scan time")
    noErrors(g)
  end)

  scenario("panel: button on the Auction House window", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600)
    g.fire("AUCTION_HOUSE_SHOW")
    local b = g.ns.Panel.ahButton
    check(b ~= nil and b:GetParent() == g.env.AuctionHouseFrame, "button on the AH frame")
    g.click(b)
    g.runTimers()
    check(g.ns.Panel.IsShown(), "opens the panel")
    g.fire("AUCTION_HOUSE_CLOSED")
    g.fire("AUCTION_HOUSE_SHOW")
    eq(#g.env.AuctionHouseFrame.children, 1, "only one button")
    -- After a /reload at the auction house, the open window is noticed.
    local saved = W.copy(g.logout())
    local again = W.newGame({ savedDB = saved, now = g.now, player = W.copy(THANDREL), items = {}, prices = {} })
    again.env.AuctionHouseFrame:Show()
    again.login()
    check(again.ns.Buyer.IsAuctionHouseOpen(), "AH open after /reload")
    noErrors(g)
  end)

  scenario("buying: stackable goods, two clicks, never above the max", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600, {
      ah = { commodities = { [8846] = {
        { unitPrice = 1100, quantity = 20 },
        { unitPrice = 1150, quantity = 15, own = true },
        { unitPrice = 1200, quantity = 25 },
        { unitPrice = 1201, quantity = 50 },
      } } },
    })
    local B = g.ns.Buyer
    g.slash("")
    g.runTimers()
    local P, w = g.ns.Panel, g.ns.Panel.widgets
    -- Choosing a row before the AH is open: told to open it.
    g.click(rowFor(g, "8846"))
    g.runTimers()
    eq(B.state, "closed", "AH closed")
    check(w.status:GetText():find("Open the Auction House", 1, true) ~= nil, "says so")
    check(not w.buy:IsEnabled(), "button disabled")
    g.fire("AUCTION_HOUSE_SHOW")
    g.runTimers()
    eq(B.state, "ready", "checked the live listings once the AH opened")
    eq(#calls(g, "StartCommoditiesPurchase") + #calls(g, "PlaceBid"), 0, "nothing bought without a click")
    -- 60 wanted at up to 12s; 45 listed at or below that by others (own row skipped).
    eq(B.Plan().quantity, 45, "only units at or below the max")
    eq(B.Plan().total, 20 * 1100 + 25 * 1200, "their cost")
    eq(w.buy:GetText(), "Buy 45 for 5g 20s", "button says what a click buys")
    local before = g.player.money
    g.click(w.buy)
    eq(B.state, "locking", "first click asks for the price")
    g.runTimers()
    eq(B.state, "confirm", "price locked")
    eq(w.buy:GetText(), "Confirm 45 for 5g 20s", "second click confirms")
    eq(#calls(g, "ConfirmCommoditiesPurchase"), 0, "not bought yet")
    g.click(w.buy)
    g.runTimers()
    eq(before - g.player.money, 52000, "paid what the check showed")
    eq(B.bought["8846"], 45, "bought recorded")
    eq(rowFor(g, "8846").cells.quantity:GetText(), "45/60", "row shows progress")
    -- Rechecked: the rest are above the max.
    eq(B.state, "none", "nothing left at or below the max")
    check(w.status:GetText():find("Bought 45 Gromsblood", 1, true) ~= nil or w.status:GetText():find("Bought 45", 1, true) ~= nil, "purchase reported")
    noErrors(g)
  end)

  scenario("buying: the price changes between check and lock", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600, {
      ah = { commodities = { [8846] = { { unitPrice = 1100, quantity = 30 }, { unitPrice = 1200, quantity = 30 } } } },
    })
    local B = g.ns.Buyer
    g.fire("AUCTION_HOUSE_SHOW")
    g.slash("")
    g.runTimers()
    g.click(rowFor(g, "8846"))
    g.runTimers()
    eq(B.Plan().quantity, 60, "all 60 wanted")
    g.ah.lockExtra = 500 -- someone bought some: the game now asks more
    local before = g.player.money
    g.click(g.ns.Panel.widgets.buy)
    g.runTimers()
    eq(#calls(g, "CancelCommoditiesPurchase") >= 1, true, "lock cancelled")
    eq(#calls(g, "ConfirmCommoditiesPurchase"), 0, "never confirmed")
    eq(g.player.money, before, "nothing spent")
    check(B.note and B.note:find("cancelled, nothing bought", 1, true) ~= nil, "explained")
    eq(B.state, "ready", "checked again")
    noErrors(g)
  end)

  scenario("buying: single auctions with PlaceBid, one per click", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600, {
      items = { ["13468"] = { name = "Black Lotus", quality = 2, maxStack = 1, sellPrice = 1000 } },
      ah = { items = { [13468] = {
        { auctionID = 11, buyout = 62000, quantity = 1 },
        { auctionID = 12, buyout = 140000, quantity = 2 },
        { auctionID = 13, buyout = 96000, quantity = 1 },
        { auctionID = 14, buyout = 50000, quantity = 1, own = true },
        { auctionID = 15, buyout = 60000, quantity = 5 },
      } } },
    })
    local B = g.ns.Buyer
    g.fire("AUCTION_HOUSE_SHOW")
    g.slash("")
    g.runTimers()
    g.click(rowFor(g, "13468"))
    g.runTimers()
    -- Wanted: 3 at up to 7g. Own auction and the 5-stack (more than wanted) are skipped.
    eq(B.Plan().auctionID, 11, "cheapest suitable auction")
    eq(g.ns.Panel.widgets.buy:GetText(), "Buy 1 for 6g 20s", "button")
    g.click(g.ns.Panel.widgets.buy)
    g.runTimers()
    eq(B.Plan().auctionID, 12, "next: the 2-stack at 7g each")
    g.click(g.ns.Panel.widgets.buy)
    g.runTimers()
    eq(B.bought["13468"], 3, "all three bought")
    eq(B.state, "done", "done")
    check(not g.ns.Panel.widgets.buy:IsEnabled(), "button off when done")
    local bids = calls(g, "PlaceBid")
    eq(#bids, 2, "one bid per click")
    eq(bids[1][1], 11, "first auction")
    eq(bids[2][1], 12, "second auction")
    eq(bids[2][2], 140000, "at its buyout")
    noErrors(g)
  end)

  scenario("buying: not enough gold, and closing stops everything", function()
    local g = game("export-v1-basic.lua", THANDREL, BASIC_SCAN + 600, {
      ah = { commodities = { [8846] = { { unitPrice = 1100, quantity = 30 }, { unitPrice = 1200, quantity = 30 } } } },
    })
    local B = g.ns.Buyer
    g.fire("AUCTION_HOUSE_SHOW")
    g.slash("")
    g.runTimers()
    g.click(rowFor(g, "8846"))
    g.runTimers()
    eq(B.state, "ready", "affordable")
    -- Spent elsewhere since: 3g left.
    g.player.money = 30000
    B.Check()
    g.runTimers()
    eq(B.state, "poor", "can't afford it")
    check(g.ns.Panel.widgets.status:GetText():find("you have 3g", 1, true) ~= nil, "says why")
    g.click(g.ns.Panel.widgets.buy)
    g.runTimers()
    eq(#calls(g, "StartCommoditiesPurchase"), 0, "clicking when poor re-checks instead of buying")
    -- Lock, then close the AH: cancelled.
    g.player.money = 1000000
    B.Check()
    g.runTimers()
    g.click(g.ns.Panel.widgets.buy)
    g.runTimers()
    eq(B.state, "confirm", "locked")
    g.fire("AUCTION_HOUSE_CLOSED")
    eq(#calls(g, "CancelCommoditiesPurchase") >= 1, true, "lock cancelled when the AH closes")
    eq(B.state, "closed", "waiting for the AH")
    -- Timeouts: the AH never answers.
    g.fire("AUCTION_HOUSE_SHOW")
    g.ah.commodities[8846] = nil
    g.ah.items[8846] = {}
    g.env.C_AuctionHouse.SendSearchQuery = function() end
    B.Check()
    g.runTimers()
    eq(B.state, "searching", "waiting")
    g.advance(7)
    g.runTimers()
    eq(B.state, "error", "gave up after a while")
    noErrors(g)
  end)
end
