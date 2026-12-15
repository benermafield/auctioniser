-- A small simulated WoW client for testing the addon outside the game.
-- Each game is a fresh global environment: addon files are loaded into it with
-- setfenv, so scenarios can't leak into each other.
local M = {}

local ADDON_DIR = "addon/Auctioniser/"

-- Parse an item link's itemKey the same way the addon should (independent copy).
local function keyOf(query)
  if type(query) == "number" then return tostring(query) end
  local s = query:match("item:([%-%d:]+)")
  local f = {}
  for x in (s .. ":"):gmatch("([^:]*):") do f[#f + 1] = x end
  local suffix = tonumber(f[7])
  if suffix and suffix ~= 0 then return f[1] .. ":" .. suffix end
  return f[1]
end
M.keyOf = keyOf

function M.tocVersion()
  for line in io.lines(ADDON_DIR .. "Auctioniser.toc") do
    local v = line:match("^## Version:%s*(%S+)")
    if v then return v end
  end
end

function M.link(itemID, name, quality, suffix)
  local colours = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee" }
  return string.format("|cff%s|Hitem:%d::::::%s:::::::|h[%s]|h|r", colours[quality or 1], itemID, suffix and tostring(suffix) or "", name)
end

--- opts:
---   player = { name, realm, faction, class, level, money }
---   items = { [itemKey] = { name, quality, itemLevel, requiredLevel, maxStack, sellPrice, classID, subclassID, bindType, icon } }
---   uncached = { [itemID] = true }   -- GetItemInfo returns nil until requested + timers run
---   bags = { [bagID] = { size = n, [slot] = { itemID, count, link, bound } } }
---   mail = { { { link, itemID, count }, ... }, ... }
---   owned = { { link, itemID, count, bid, buyout, timeLeft, status } }
---   prices = { [itemKey] = { price, ageDays, exact } }  -- Auctionator; nil = not installed
---   auctionatorIdOnly = true   -- simulate an Auctionator without the ...ByItemLink functions
---   history = { [dbKey] = { { rawDay, minSeen, available }, ... } }  -- Auctionator.Database
---   scanDay0 = Auctionator.Constants.SCAN_DAY_0
---   zone = { real, sub }       -- for neutral auction house detection
---   api = "modern" | "legacy"
---   savedDB = previous AuctioniserDB (as if loaded from disk)
---   now = start time
function M.newGame(opts)
  local g = { now = opts.now or 1765800000, printed = {}, errors = {}, timers = {}, inCombat = false }
  local env = setmetatable({}, { __index = _G })
  g.env = env
  local events = {}
  local frames = {}

  -- core
  env.time = function() return g.now end
  env.GetBuildInfo = function() return "1.60.1", "71346", "Jan 1 2026", 16001 end
  env.GetLocale = function() return "enGB" end
  env.InCombatLockdown = function() return g.inCombat end
  env.geterrorhandler = function() return function(err) table.insert(g.errors, err) end end
  env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(g.printed, msg) end }
  env.SlashCmdList = {}
  env.C_AddOns = {
    GetAddOnMetadata = function(addon, field)
      if addon == "Auctioniser" and field == "Version" then return M.tocVersion() end
      if addon == "Auctionator" and field == "Version" then return "10.0.0" end
    end,
  }
  env.C_Timer = { After = function(_, fn) table.insert(g.timers, fn) end }
  env.CreateFrame = function()
    local f = { scripts = {} }
    function f:RegisterEvent(e)
      events[e] = events[e] or {}
      table.insert(events[e], self)
    end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    table.insert(frames, f)
    return f
  end

  -- player
  local p = opts.player
  env.UnitName = function() return p.name end
  env.GetRealmName = function() return p.realm end
  env.UnitFactionGroup = function() return p.faction end
  env.UnitClass = function() return p.class, p.class end
  env.UnitLevel = function() return p.level end
  env.GetMoney = function() return p.money end

  -- items
  g.requested = {}
  local function itemInfo(query)
    local key = keyOf(query)
    local itemID = tonumber(key:match("^(%d+)"))
    if opts.uncached and opts.uncached[itemID] then return nil end
    local i = opts.items[key]
    if not i then return nil end
    local link = M.link(itemID, i.name, i.quality, key:match(":(%-?%d+)$"))
    return i.name, link, i.quality, i.itemLevel, i.requiredLevel, "Type", "Subtype", i.maxStack, "", i.icon,
      i.sellPrice or 0, i.classID, i.subclassID, i.bindType
  end
  local function requestLoad(itemID)
    g.requested[itemID] = true
    table.insert(g.timers, function()
      if opts.uncached then opts.uncached[itemID] = nil end
      g.fire("GET_ITEM_INFO_RECEIVED", itemID, true)
    end)
  end

  -- containers
  local bags = opts.bags or {}
  local function numSlots(bag) return bags[bag] and bags[bag].size or 0 end
  local function slotItem(bag, slot) return bags[bag] and bags[bag][slot] end
  g.bags = bags

  if opts.api == "legacy" then
    env.GetItemInfo = itemInfo
    env.GetContainerNumSlots = numSlots
    env.GetContainerItemInfo = function(bag, slot)
      local s = slotItem(bag, slot)
      if not s then return nil end
      return 134400, s.count, false, 1, false, false, s.link, false, false, s.itemID, s.bound
    end
    env.NUM_BAG_SLOTS = 4
    env.BANK_CONTAINER = -1
    env.NUM_BANKBAGSLOTS = 6
    env.GetNumAuctionItems = function() return #(opts.owned or {}) end
    env.GetAuctionItemInfo = function(_, i)
      local a = opts.owned[i]
      return "name", 1, a.count, 1, true, 1, "", a.bid, 1, a.buyout, 0, nil, nil, "me", "me", a.status or 0, a.itemID
    end
    env.GetAuctionItemLink = function(_, i) return opts.owned[i].link end
    env.GetAuctionItemTimeLeft = function(_, i) return opts.owned[i].timeLeft end
  else
    env.C_Item = { GetItemInfo = itemInfo, RequestLoadItemDataByID = requestLoad }
    env.C_Container = {
      GetContainerNumSlots = numSlots,
      GetContainerItemInfo = function(bag, slot)
        local s = slotItem(bag, slot)
        if not s then return nil end
        return { itemID = s.itemID, stackCount = s.count, hyperlink = s.link, isBound = s.bound, iconFileID = 1 }
      end,
    }
    env.NUM_BAG_SLOTS = 4
    env.NUM_CHARACTER_BANK_SLOTS = 2
    env.Enum = { BagIndex = { ReagentBag = 5, Characterbanktab = -2, CharacterBankTab_1 = 6 } }
    env.C_AuctionHouse = {
      QueryOwnedAuctions = function() g.ownedQueried = true end,
      GetNumOwnedAuctions = function() return #(opts.owned or {}) end,
      GetOwnedAuctionInfo = function(i)
        local a = opts.owned[i]
        return {
          itemKey = { itemID = a.itemID },
          itemLink = a.link,
          quantity = a.count,
          bidAmount = a.bid,
          buyoutAmount = a.buyout,
          timeLeft = a.timeLeft,
          status = a.status or 0,
        }
      end,
    }
  end

  -- mail
  env.ATTACHMENTS_MAX_RECEIVE = 16
  env.GetInboxNumItems = function() return #(opts.mail or {}), #(opts.mail or {}) end
  env.GetInboxItemLink = function(i, j) local a = opts.mail[i][j]; return a and a.link end
  env.GetInboxItem = function(i, j) local a = opts.mail[i][j]; return "name", a.itemID, 1, a.count, 1, true end

  -- Auctionator: API v1 functions take (callerID, itemLink) or (callerID, itemID) and
  -- raise errors on wrong argument types, like the real addon.
  if opts.prices then
    g.priceQueries = 0
    local function lookup(field)
      return function(callerID, arg, kind)
        assert(type(callerID) == "string", "Auctionator: callerID must be a string")
        if kind == "link" then
          assert(type(arg) == "string" and arg:find("|Hitem:"), "Auctionator: expected an item link")
        else
          assert(type(arg) == "number", "Auctionator: itemID must be a number")
        end
        g.priceQueries = g.priceQueries + 1
        local pr = opts.prices[keyOf(arg)]
        -- Auctionator falls back to the base item's price for unknown variants.
        if not pr and type(arg) == "string" then
          local base = opts.prices[keyOf(arg):match("^(%d+)")]
          if base then
            if field == 3 then return false end
            return base[field]
          end
        end
        if not pr then return nil end
        if field == 3 then return pr[3] ~= false end
        return pr[field]
      end
    end
    local function byLink(f) local l = lookup(f); return function(c, a) return l(c, a, "link") end end
    local function byID(f) local l = lookup(f); return function(c, a) return l(c, a, "id") end end
    local v1 = {
      GetAuctionPriceByItemID = byID(1),
      GetAuctionAgeByItemID = byID(2),
      IsAuctionDataExactByItemID = byID(3),
    }
    if not opts.auctionatorIdOnly then
      v1.GetAuctionPriceByItemLink = byLink(1)
      v1.GetAuctionAgeByItemLink = byLink(2)
      v1.IsAuctionDataExactByItemLink = byLink(3)
    end
    -- Internals other addons rely on (not part of API v1): the EventBus with Full Scan
    -- events, the price database's daily history and DB keys from links.
    local listeners = {}
    local SCAN_COMPLETE = "full_scan_complete"
    env.Auctionator = {
      API = { v1 = v1 },
      Constants = { SCAN_DAY_0 = opts.scanDay0 },
      FullScan = { Events = { ScanComplete = SCAN_COMPLETE } },
      EventBus = {
        Register = function(self, listener, eventNames)
          assert(type(self) == "table" and type(listener.ReceiveEvent) == "function", "EventBus:Register(listener, events)")
          for _, e in ipairs(eventNames) do
            listeners[e] = listeners[e] or {}
            table.insert(listeners[e], listener)
          end
        end,
      },
      Utilities = {
        DBKeyFromLink = function(link, callback)
          assert(type(link) == "string" and type(callback) == "function", "DBKeyFromLink(link, callback)")
          callback({ keyOf(link):match("^(%d+)") })
        end,
      },
      Database = {
        GetPriceHistory = function(self, dbKey)
          assert(type(self) == "table" and type(dbKey) == "string", "Database:GetPriceHistory(dbKey)")
          g.historyQueries = (g.historyQueries or 0) + 1
          local out = {}
          for _, h in ipairs((opts.history or {})[dbKey] or {}) do
            out[#out + 1] = { rawDay = h[1], minSeen = h[2], maxSeen = h[2], available = h[3], date = "?" }
          end
          return out
        end,
      },
    }
    -- Simulate an Auctionator Full Scan finishing. auctions: { { itemID, count, buyout, owner, name, quality } }
    function g.fullScan(auctions)
      local raw = {}
      for _, a in ipairs(auctions) do
        local info = { a.name or "?", 0, a.count, a.quality or 1, true, 1, 0, 1, 0, a.buyout or 0, 0, false, nil, a.owner, a.owner, 0, a.itemID, true }
        raw[#raw + 1] = { replicateInfo = info, itemLink = a.link }
      end
      for _, l in ipairs(listeners[SCAN_COMPLETE] or {}) do l:ReceiveEvent(SCAN_COMPLETE, raw) end
    end
  end
  env.GetRealZoneText = function() return opts.zone and opts.zone[1] or "Stormwind City" end
  env.GetSubZoneText = function() return opts.zone and opts.zone[2] or "Trade District" end

  env.AuctioniserDB = opts.savedDB

  function g.fire(event, ...)
    for _, f in ipairs(events[event] or {}) do f.scripts.OnEvent(f, event, ...) end
  end
  function g.runTimers()
    while #g.timers > 0 do
      local fns = g.timers
      g.timers = {}
      for _, fn in ipairs(fns) do fn() end
    end
  end
  function g.slash(msg) env.SlashCmdList.AUCTIONISER(msg) end
  function g.advance(seconds) g.now = g.now + seconds end

  -- Load the addon files listed in the TOC, in order, sharing one namespace.
  local ns = {}
  g.ns = ns
  for line in io.lines(ADDON_DIR .. "Auctioniser.toc") do
    if line:match("%.lua%s*$") then
      local path = ADDON_DIR .. line:gsub("\\", "/"):gsub("%s+$", "")
      local chunk = assert(loadfile(path))
      setfenv(chunk, env)
      chunk("Auctioniser", ns)
    end
  end

  -- Standard login sequence.
  function g.login()
    g.fire("ADDON_LOADED", "Auctioniser")
    g.fire("PLAYER_LOGIN")
    g.fire("BAG_UPDATE_DELAYED")
  end
  function g.logout()
    g.fire("PLAYER_LOGOUT")
    return env.AuctioniserDB
  end
  return g
end

---------------------------------------------------------------------------
-- SavedVariables writer, in the layout the WoW client uses
-- (["key"] = value, and "-- [n]" after array entries). Keys are sorted so
-- the output is stable.
---------------------------------------------------------------------------
local function isArray(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  for i = 1, n do if t[i] == nil then return false end end
  return n > 0
end

local function writeValue(out, v, indent)
  local tv = type(v)
  if tv == "string" then
    out[#out + 1] = string.format("%q", v)
  elseif tv == "number" then
    out[#out + 1] = (v == math.floor(v)) and string.format("%d", v) or tostring(v)
  elseif tv == "boolean" then
    out[#out + 1] = tostring(v)
  elseif tv == "table" then
    local pad = string.rep("\t", indent + 1)
    out[#out + 1] = "{\n"
    if isArray(v) then
      for i, item in ipairs(v) do
        out[#out + 1] = pad
        writeValue(out, item, indent + 1)
        out[#out + 1] = string.format(", -- [%d]\n", i)
      end
    else
      local keys = {}
      for k in pairs(v) do keys[#keys + 1] = k end
      table.sort(keys, function(a, b)
        if type(a) == type(b) then return a < b end
        return type(a) == "number"
      end)
      for _, k in ipairs(keys) do
        out[#out + 1] = pad
        out[#out + 1] = type(k) == "number" and string.format("[%d] = ", k) or string.format("[%q] = ", k)
        writeValue(out, v[k], indent + 1)
        out[#out + 1] = ",\n"
      end
    end
    out[#out + 1] = string.rep("\t", indent) .. "}"
  else
    error("cannot save a " .. tv)
  end
end

function M.serialize(name, value)
  local out = { "\n", name, " = " }
  writeValue(out, value, 0)
  out[#out + 1] = "\n"
  return table.concat(out)
end

-- Deep copy (to simulate writing to disk and reading back next session).
function M.copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = M.copy(x) end
  return t
end

return M
