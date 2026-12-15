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


---------------------------------------------------------------------------
-- UI widgets. Only methods the real client has are allowed (per widget type), so a typo in the
-- addon's UI code fails the tests instead of erroring in game. Layout isn't simulated.
---------------------------------------------------------------------------
local function set(list)
  local t = {}
  for _, k in ipairs(list) do t[k] = true end
  return t
end
local REGION = { "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight", "GetWidth",
  "GetHeight", "Show", "Hide", "IsShown", "SetShown", "IsVisible", "GetParent", "GetName", "SetAlpha" }
local FRAME = { "SetScript", "GetScript", "HookScript", "EnableMouse", "EnableMouseWheel", "SetMovable", "RegisterForDrag",
  "StartMoving", "StopMovingOrSizing", "SetClampedToScreen", "SetFrameStrata", "SetFrameLevel", "CreateFontString",
  "CreateTexture", "RegisterEvent", "UnregisterEvent", "SetToplevel" }
local function concat(...)
  local out = {}
  for _, list in ipairs({ ... }) do for _, k in ipairs(list) do out[#out + 1] = k end end
  return out
end
local METHODS = {
  Frame = set(concat(REGION, FRAME)),
  Button = set(concat(REGION, FRAME, { "SetText", "GetText", "Enable", "Disable", "IsEnabled", "SetEnabled",
    "SetHighlightTexture", "SetNormalTexture", "SetPushedTexture", "Click", "GetFontString", "SetNormalFontObject" })),
  Slider = set(concat(REGION, FRAME, { "SetValueStep", "SetValue", "GetValue", "SetMinMaxValues", "GetMinMaxValues",
    "SetThumbTexture", "SetOrientation", "SetObeyStepOnDrag" })),
  EditBox = set(concat(REGION, FRAME, { "SetText", "GetText", "SetMultiLine", "SetMaxLetters", "SetAutoFocus", "SetFocus",
    "ClearFocus", "SetFontObject", "HighlightText", "SetTextInsets" })),
  GameTooltip = set(concat(REGION, FRAME, { "SetOwner", "SetText", "AddLine", "SetHyperlink", "ClearLines", "NumLines" })),
  FontString = set(concat(REGION, { "SetText", "GetText", "SetWordWrap", "SetJustifyH", "SetJustifyV", "SetTextColor",
    "SetFontObject", "SetNonSpaceWrap" })),
  Texture = set(concat(REGION, { "SetColorTexture", "SetTexture", "SetVertexColor", "SetBlendMode" })),
}
local BACKDROP = set({ "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor" })
local TEMPLATES = {
  UIPanelButtonTemplate = "Button",
  UIPanelCloseButton = "Button",
  BackdropTemplate = "any",
  InputBoxTemplate = "EditBox",
}

local Widget = {}

local function newWidget(g, kind, name, parent, template)
  local w = { g = g, kind = kind, name = name, parent = parent, scripts = {}, shown = true, enabled = true, text = nil,
    value = 0, min = 0, max = 0, children = {}, lines = {}, backdrop = false }
  if template then
    for t in template:gmatch("[^,%s]+") do
      local want = TEMPLATES[t]
      assert(want, "unknown frame template " .. t)
      assert(want == "any" or want == kind, t .. " is not a template for a " .. kind)
      if t == "BackdropTemplate" then w.backdrop = true end
    end
  end
  if parent then table.insert(parent.children, w) end
  g.widgets[#g.widgets + 1] = w
  return setmetatable(w, {
    __index = function(self, key)
      local impl = Widget[key]
      local allowed = METHODS[kind][key] or (self.backdrop and BACKDROP[key])
      if impl and allowed then return impl end
      if allowed then return function() end end
      if impl == nil and type(key) == "string" and key:match("^[A-Z]") then
        error(string.format("%s has no method %s", kind, key), 2)
      end
      return nil
    end,
  })
end

function Widget:SetScript(event, fn) self.scripts[event] = fn end
function Widget:GetScript(event) return self.scripts[event] end
function Widget:HookScript(event, fn)
  local old = self.scripts[event]
  self.scripts[event] = function(...) if old then old(...) end fn(...) end
end
function Widget:Show()
  if not self.shown then
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
  end
end
function Widget:Hide()
  if self.shown then
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
  end
end
function Widget:IsShown() return self.shown end
function Widget:IsVisible()
  local w = self
  while w do
    if not w.shown then return false end
    w = w.parent
  end
  return true
end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:GetParent() return self.parent end
function Widget:GetName() return self.name end
function Widget:SetText(t) self.text = t end
function Widget:GetText() return self.text end
function Widget:Enable() self.enabled = true end
function Widget:Disable() self.enabled = false end
function Widget:SetEnabled(v) self.enabled = v and true or false end
function Widget:IsEnabled() return self.enabled end
function Widget:SetMinMaxValues(lo, hi)
  self.min, self.max = lo, hi
  local clamped = math.min(hi, math.max(lo, self.value))
  if clamped ~= self.value then self:SetValue(clamped) end
end
function Widget:GetMinMaxValues() return self.min, self.max end
function Widget:SetValue(v)
  v = math.min(self.max, math.max(self.min, v))
  if v ~= self.value then
    self.value = v
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
  end
end
function Widget:GetValue() return self.value end
function Widget:CreateFontString(name) return newWidget(self.g, "FontString", name, self) end
function Widget:CreateTexture(name) return newWidget(self.g, "Texture", name, self) end
function Widget:SetOwner(owner) self.owner = owner; self.lines = {} end
function Widget:ClearLines() self.lines = {} end
function Widget:AddLine(t) table.insert(self.lines, t) end
function Widget:SetHyperlink(link) self.lines = { link } end
function Widget:NumLines() return #self.lines end
function Widget:Click(...) if self.enabled and self.scripts.OnClick then self.scripts.OnClick(self, ...) end end

M.newWidget = newWidget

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
  -- Timers run when due: g.runTimers() runs everything due within a second (short delays);
  -- longer ones (timeouts) wait until g.advance() moves the clock past them.
  env.C_Timer = { After = function(seconds, fn) table.insert(g.timers, { due = g.now + (seconds or 0), fn = fn }) end }
  g.widgets = {}
  local KINDS = { Frame = true, Button = true, Slider = true, EditBox = true, GameTooltip = true }
  -- Events each kind of client lacks: Forever (modern) has no classic auction events, and the
  -- legacy client has none of the modern auction house's.
  local UNKNOWN_EVENTS = {
    modern = { AUCTION_OWNED_LIST_UPDATE = true },
    legacy = { OWNED_AUCTIONS_UPDATED = true, COMMODITY_SEARCH_RESULTS_UPDATED = true, ITEM_SEARCH_RESULTS_UPDATED = true,
      COMMODITY_PRICE_UPDATED = true, COMMODITY_PRICE_UNAVAILABLE = true, COMMODITY_PURCHASE_SUCCEEDED = true,
      COMMODITY_PURCHASE_FAILED = true, AUCTION_HOUSE_PURCHASE_COMPLETED = true },
  }
  env.CreateFrame = function(kind, name, parent, template)
    assert(KINDS[kind], "CreateFrame: unsupported frame type " .. tostring(kind))
    local f = newWidget(g, kind, name, parent, template)
    f.g = g
    -- Event frames: dispatched by g.fire.
    rawset(f, "RegisterEvent", function(self, e)
      -- Like the real client, events it doesn't have are an error.
      if UNKNOWN_EVENTS[opts.api or "modern"][e] then
        error('Frame:RegisterEvent(): Attempt to register unknown event "' .. e .. '"', 2)
      end
      events[e] = events[e] or {}
      table.insert(events[e], self)
    end)
    if name then env[name] = f end
    table.insert(frames, f)
    return f
  end
  env.UIParent = env.CreateFrame("Frame", "UIParent")
  env.GameTooltip = env.CreateFrame("GameTooltip", "GameTooltip", env.UIParent)
  env.GameTooltip:Hide()
  env.UISpecialFrames = {}
  env.BackdropTemplateMixin = {}
  for _, font in ipairs({ "GameFontNormal", "GameFontNormalSmall", "GameFontNormalLarge", "GameFontHighlight",
    "GameFontHighlightSmall", "ChatFontNormal" }) do
    env[font] = { font = font }
  end
  env.ITEM_QUALITY_COLORS = {}
  for q, hex in pairs({ [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee" }) do
    env.ITEM_QUALITY_COLORS[q] = { hex = "|c" .. hex }
  end
  -- Clicks are hardware events: protected functions (purchases) may only run inside one.
  g.hardware = false
  function g.click(button, ...)
    assert(button:IsVisible(), "clicked a hidden button")
    g.hardware = true
    local ok, err = pcall(button.Click, button, ...)
    g.hardware = false
    if not ok then error(err, 2) end
  end
  local function protected(name)
    if not g.hardware then table.insert(g.errors, "ADDON_ACTION_BLOCKED: " .. name .. " outside a click") end
    return g.hardware
  end

  -- player
  local p = opts.player
  env.UnitName = function() return p.name end
  env.GetRealmName = function() return p.realm end
  env.UnitFactionGroup = function() return p.faction end
  env.UnitClass = function() return p.class, p.class end
  env.UnitLevel = function() return p.level end
  env.GetMoney = function() return p.money end
  g.player = p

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
    table.insert(g.timers, { due = g.now, fn = function()
      if opts.uncached then opts.uncached[itemID] = nil end
      g.fire("GET_ITEM_INFO_RECEIVED", itemID, true)
    end })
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

    -- Buying. opts.ah = { commodities = { [itemID] = { { unitPrice, quantity, own }, ... } },
    --   items = { [itemID] = { { auctionID, buyout, quantity, link, own }, ... } } }
    -- Search results arrive as events on the next timer run; purchases need a click (g.hardware).
    local ah = opts.ah or { commodities = {}, items = {} }
    ah.commodities = ah.commodities or {}
    ah.items = ah.items or {}
    g.ah = ah
    g.ahCalls = {}
    local function call(name, ...)
      table.insert(g.ahCalls, { name = name, ... })
    end
    local function cheapest(itemID, quantity)
      local rows = {}
      for _, r in ipairs(ah.commodities[itemID] or {}) do
        if not r.own then rows[#rows + 1] = r end
      end
      table.sort(rows, function(a, b) return a.unitPrice < b.unitPrice end)
      local total, left = 0, quantity
      for _, r in ipairs(rows) do
        local take = math.min(left, r.quantity)
        total = total + take * r.unitPrice
        left = left - take
        if left == 0 then break end
      end
      return left == 0 and total or nil, rows
    end
    local AH = env.C_AuctionHouse
    env.Enum.AuctionHouseSortOrder = { Price = 0, Name = 1, Level = 2, Bid = 3, Buyout = 4 }
    AH.MakeItemKey = function(itemID) return { itemID = itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
    AH.GetItemKeyInfo = function(itemKey)
      return { itemID = itemKey.itemID, isCommodity = ah.commodities[itemKey.itemID] ~= nil }
    end
    AH.SendSearchQuery = function(itemKey, sorts, separateOwner)
      call("SendSearchQuery", itemKey.itemID, separateOwner)
      g.later(function()
        if ah.commodities[itemKey.itemID] then
          g.fire("COMMODITY_SEARCH_RESULTS_UPDATED", itemKey.itemID)
        else
          g.fire("ITEM_SEARCH_RESULTS_UPDATED", itemKey)
        end
      end)
    end
    AH.GetNumCommoditySearchResults = function(itemID) return #(ah.commodities[itemID] or {}) end
    AH.GetCommoditySearchResultInfo = function(itemID, i)
      local r = ah.commodities[itemID][i]
      return r and { itemID = itemID, unitPrice = r.unitPrice, quantity = r.quantity, containsOwnerItem = r.own or false,
        containsAccountItem = false }
    end
    AH.GetNumItemSearchResults = function(itemKey) return #(ah.items[itemKey.itemID] or {}) end
    AH.GetItemSearchResultInfo = function(itemKey, i)
      local r = ah.items[itemKey.itemID][i]
      return r and { auctionID = r.auctionID, buyoutAmount = r.buyout, quantity = r.quantity, itemLink = r.link,
        containsOwnerItem = r.own or false, containsAccountItem = false, itemKey = itemKey }
    end
    AH.StartCommoditiesPurchase = function(itemID, quantity)
      call("StartCommoditiesPurchase", itemID, quantity)
      if not protected("StartCommoditiesPurchase") then return end
      local total = cheapest(itemID, quantity)
      if ah.lockExtra then total = total and total + ah.lockExtra end
      g.later(function()
        if total then
          g.locked = { itemID = itemID, quantity = quantity, total = total }
          g.fire("COMMODITY_PRICE_UPDATED", math.floor(total / quantity), total)
        else
          g.fire("COMMODITY_PRICE_UNAVAILABLE")
        end
      end)
    end
    AH.CancelCommoditiesPurchase = function()
      call("CancelCommoditiesPurchase")
      g.locked = nil
    end
    AH.ConfirmCommoditiesPurchase = function(itemID, quantity)
      call("ConfirmCommoditiesPurchase", itemID, quantity)
      if not protected("ConfirmCommoditiesPurchase") then return end
      local lock = g.locked
      assert(lock and lock.itemID == itemID and lock.quantity == quantity, "confirm without a matching price lock")
      g.locked = nil
      -- Take the units, cheapest first.
      local _, rows = cheapest(itemID, quantity)
      local left = quantity
      for _, r in ipairs(rows) do
        local take = math.min(left, r.quantity)
        r.quantity = r.quantity - take
        left = left - take
      end
      for i = #ah.commodities[itemID], 1, -1 do
        if ah.commodities[itemID][i].quantity == 0 then table.remove(ah.commodities[itemID], i) end
      end
      p.money = p.money - lock.total
      g.spent = (g.spent or 0) + lock.total
      g.later(function() g.fire("COMMODITY_PURCHASE_SUCCEEDED") end)
    end
    AH.PlaceBid = function(auctionID, amount)
      call("PlaceBid", auctionID, amount)
      if not protected("PlaceBid") then return end
      for _, list in pairs(ah.items) do
        for i, r in ipairs(list) do
          if r.auctionID == auctionID then
            assert(amount == r.buyout, "PlaceBid with the wrong amount")
            table.remove(list, i)
            p.money = p.money - amount
            g.spent = (g.spent or 0) + amount
            g.later(function() g.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", auctionID) end)
            return
          end
        end
      end
      g.later(function() g.fire("UI_ERROR_MESSAGE", 1, "That auction is gone.") end)
    end
    env.AuctionHouseFrame = env.CreateFrame("Frame", "AuctionHouseFrame", env.UIParent)
    env.AuctionHouseFrame:Hide()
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
    local SUMMARY_COMPLETE = "summary_scan_complete"
    g.auctionatorConfig = { replicate_scan_3 = opts.replicateScan or false }
    env.Auctionator = {
      API = { v1 = v1 },
      Constants = { SCAN_DAY_0 = opts.scanDay0 },
      FullScan = { Events = { ScanComplete = SCAN_COMPLETE } },
      IncrementalScan = { Events = { ScanComplete = SUMMARY_COMPLETE } },
      -- Its settings: the Full Scan button runs the summary scan unless REPLICATE_SCAN is on (off by default).
      Config = {
        Options = { REPLICATE_SCAN = "replicate_scan_3" },
        Get = function(key) return g.auctionatorConfig[key] end,
        Set = function(key, value) g.auctionatorConfig[key] = value end,
      },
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
    -- Its auction house request queue and item key lookup, used when buying.
    env.Auctionator.AH = {
      Queue = { Enqueue = function(self, fn)
        assert(type(self) == "table" and type(fn) == "function", "Queue:Enqueue(fn)")
        g.later(fn)
      end },
      GetItemKeyInfo = function(itemKey, callback)
        g.later(function() callback(env.C_AuctionHouse.GetItemKeyInfo(itemKey)) end)
      end,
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
    -- Simulate Auctionator's summary-mode Full Scan finishing: browse results, lowest price per item.
    function g.summaryScan()
      local raw = { { itemKey = { itemID = 2589, itemLevel = 1, itemSuffix = 0, battlePetSpeciesID = 0 }, totalQuantity = 50, minPrice = 180 } }
      for _, l in ipairs(listeners[SUMMARY_COMPLETE] or {}) do l:ReceiveEvent(SUMMARY_COMPLETE, raw) end
    end
  end
  env.GetRealZoneText = function() return opts.zone and opts.zone[1] or "Stormwind City" end
  env.GetSubZoneText = function() return opts.zone and opts.zone[2] or "Trade District" end

  env.AuctioniserDB = opts.savedDB

  function g.fire(event, ...)
    local ahFrame = rawget(env, "AuctionHouseFrame")
    if ahFrame and event == "AUCTION_HOUSE_SHOW" then ahFrame:Show() end
    if ahFrame and event == "AUCTION_HOUSE_CLOSED" then ahFrame:Hide() end
    for _, f in ipairs(events[event] or {}) do f.scripts.OnEvent(f, event, ...) end
  end
  function g.runTimers()
    local ran = true
    while ran do
      ran = false
      local pending = g.timers
      g.timers = {}
      for _, t in ipairs(pending) do
        if t.due <= g.now + 1 then
          t.fn()
          ran = true
        else
          table.insert(g.timers, t)
        end
      end
    end
  end
  function g.later(fn) table.insert(g.timers, { due = g.now, fn = fn }) end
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
