-- Refreshing the export, and the /aucz slash command.
-- The game writes AuctioniserDB to disk only on logout or /reload.
local _, ns = ...

-- Every itemKey referenced by a character on the current auction house,
-- mapped to the best query for price lookups (a link if we have one).
local function itemsOnThisAuctionHouse()
  local serverKey = ns.ServerKey()
  local queries = {}
  for _, c in pairs(ns.db.characters) do
    local cKey = c.faction and (c.realm .. "-" .. c.faction) or c.realm
    if cKey == serverKey then
      local function addList(list)
        for _, entry in ipairs(list or {}) do
          local info = ns.db.items[entry.itemKey]
          queries[entry.itemKey] = (info and info.link) or ns.ItemIDFromKey(entry.itemKey)
        end
      end
      for _, loc in pairs(c.locations or {}) do addList(loc.items) end
      if c.auctions then addList(c.auctions.items) end
    end
  end
  return queries
end

-- Drop item details nothing refers to any more (no character holds it and it isn't in a
-- stored auction house scan), so the file doesn't grow forever.
local function pruneItems()
  local used = {}
  for _, market in pairs(ns.db.market.auctionator or {}) do
    for itemKey in pairs(market.listings and market.listings.items or {}) do used[itemKey] = true end
  end
  for _, c in pairs(ns.db.characters) do
    for _, loc in pairs(c.locations or {}) do
      for _, e in ipairs(loc.items or {}) do used[e.itemKey] = true end
    end
    for _, e in ipairs(c.auctions and c.auctions.items or {}) do used[e.itemKey] = true end
  end
  for itemKey in pairs(ns.db.items) do
    if not used[itemKey] then ns.db.items[itemKey] = nil end
  end
end

local function collectMarket()
  local market = ns.Auctionator.Collect(itemsOnThisAuctionHouse())
  if market then
    ns.db.market.auctionator = ns.db.market.auctionator or {}
    local previous = ns.db.market.auctionator[ns.ServerKey()]
    -- The last full scan's listings stay until the next scan replaces them.
    market.listings = previous and previous.listings
    ns.db.market.auctionator[ns.ServerKey()] = market
  end
  -- Data from the earlier Auctioneer-based version (0.1.0) is no longer used.
  ns.db.market.auctioneer = nil
  return market
end

-- Bring everything up to date. Safe to call often.
function ns.Refresh()
  ns.CollectCharacter()
  ns.CollectBags()
  ns.CollectBank()
  ns.RetryPendingItems()
  pruneItems()
  local market = collectMarket()
  local _, build, _, interfaceVersion = GetBuildInfo()
  ns.db.client = { interfaceVersion = interfaceVersion, build = build, locale = GetLocale() }
  ns.db.addonVersion = ns.VERSION
  ns.db.exportedAt = ns.Now()
  return market
end

ns.On("PLAYER_LOGOUT", function()
  if ns.db then ns.Refresh() end
end)

---------------------------------------------------------------------------
-- /auctioniser, /aucz
---------------------------------------------------------------------------
local function countItems(loc)
  local n = 0
  for _, e in ipairs(loc and loc.items or {}) do n = n + e.count end
  return n
end

local function age(t)
  if not t then return "never recorded" end
  local d = ns.Now() - t
  if d < 60 then return "just now" end
  if d < 3600 then return math.floor(d / 60) .. " min ago" end
  if d < 86400 then return math.floor(d / 3600) .. " h ago" end
  return math.floor(d / 86400) .. " days ago"
end

local function status()
  local c = ns.CurrentCharacter()
  ns.Print(string.format("%s (%s)", ns.CharacterKey(), ns.ServerKey()))
  for _, loc in ipairs({ "bags", "bank", "mail" }) do
    local data = c.locations[loc]
    ns.Print(string.format("  %s: %d items, %s", loc, countItems(data), age(data and data.updatedAt)))
  end
  ns.Print(string.format("  own auctions: %d, %s", c.auctions and #c.auctions.items or 0, age(c.auctions and c.auctions.updatedAt)))
  local market = ns.db.market.auctionator and ns.db.market.auctionator[ns.ServerKey()]
  if not ns.Auctionator.IsAvailable() then
    ns.Print("  Auctionator: not loaded (no prices will be exported)")
  else
    local n = 0
    for _ in pairs(market and market.prices or {}) do n = n + 1 end
    ns.Print(string.format("  Auctionator prices: %d items, read %s", n, age(market and market.collectedAt)))
  end
  local scan = ns.AuctionatorScan
  local replicate = scan.ReplicateMode()
  if replicate == false then
    ns.Print("  Auctionator's Full Scan: |cffff5050summary mode|r (recommendations need replicate mode: type /aucz replicate)")
  elseif replicate then
    ns.Print("  Auctionator's Full Scan: replicate mode (lists every auction)")
  end
  if scan.busy then
    ns.Print("  full scan: reading one now...")
  elseif scan.HasFailed() then
    ns.Print("  full scan: the last one couldn't be recorded (type /aucz rescan to try again)")
  elseif not scan.listening and ns.Auctionator.IsAvailable() then
    ns.Print("  full scan: can't listen for Auctionator's full scans (this Auctionator version isn't supported)")
  end
  for houseKey, m in pairs(ns.db.market.auctionator or {}) do
    if m.listings then
      local n = 0
      for _ in pairs(m.listings.items or {}) do n = n + 1 end
      ns.Print(string.format("  full scan (%s): %d auctions of %d items, %s", houseKey, m.listings.auctions or 0, n, age(m.listings.scannedAt)))
    end
  end
  local pendingN = ns.PendingItemCount()
  if pendingN > 0 then ns.Print(string.format("  %d items still loading from the server", pendingN)) end
  local chars = 0
  for _ in pairs(ns.db.characters) do chars = chars + 1 end
  ns.Print(string.format("  characters on this account: %d", chars))
end

local function export()
  local market = ns.Refresh()
  if not market then
    ns.Print("Auctionator isn't loaded, so no prices were included. Your items were still recorded.")
  end
  ns.Print("Data ready. Type |cffffff00/reload|r so the game saves it, then upload")
  ns.Print("  WTF/Account/<ACCOUNT>/SavedVariables/Auctioniser.lua")
  ns.Print("  at " .. ns.WEBSITE)
  ns.Print("Tip: open your bank and mailbox, and run an Auctionator Full Scan at the auction house, first so they're included.")
end

local function help()
  ns.Print("v" .. ns.VERSION .. " commands:")
  ns.Print("  /aucz – open the recommendations panel")
  ns.Print("  /aucz export – refresh everything and explain how to upload")
  ns.Print("  /aucz status – show what has been recorded and how fresh it is")
  ns.Print("  /aucz rescan – try recording the last full scan again, if it failed")
  ns.Print("  /aucz replicate – make Auctionator's Full Scan list every auction (/aucz replicate off to undo)")
  ns.Print("  /aucz help – this list")
end

SLASH_AUCTIONISER1 = "/auctioniser"
SLASH_AUCTIONISER2 = "/aucz"
SlashCmdList.AUCTIONISER = function(msg)
  local cmd = (msg or ""):lower():match("^%s*(%S*)")
  if cmd == "export" then
    export()
  elseif cmd == "status" then
    status()
  elseif cmd == "replicate" then
    local off = (msg or ""):lower():match("^%s*%S+%s+(%S+)") == "off"
    if ns.AuctionatorScan.ReplicateMode() == nil then
      ns.Print("this Auctionator has no scan mode setting: its Full Scan already lists every auction.")
    elseif ns.AuctionatorScan.SetReplicateMode(not off) then
      if off then
        ns.Print("Auctionator's Full Scan is back to its summary mode (recommendations can't use it).")
      else
        ns.Print("Auctionator's Full Scan now uses its replicate mode, which lists every auction. "
          .. "Run Full Scan at the auction house (Auctionator allows one every 15 minutes). /aucz replicate off undoes this.")
      end
      if ns.Panel then ns.Panel.Render() end
    else
      ns.Print("couldn't change Auctionator's setting: in its options, Advanced, tick \"Use alternate slower scan mode by default\".")
    end
  elseif cmd == "rescan" then
    if not ns.AuctionatorScan.Retry() then
      ns.Print("no failed full scan to retry. Run Auctionator's Full Scan at the auction house.")
    end
  elseif cmd == "" then
    ns.Panel.Toggle()
  else
    help()
  end
end
