-- Prices from Auctionator, through its public API (Auctionator.API.v1).
-- Auctionator records the lowest buyout per item each time it scans or sees the AH.
-- We never read Auctionator's own saved files (ADR-0003, ADR-0007).
local ADDON_NAME, ns = ...

local Source = {}
ns.Auctionator = Source

-- Auctionator checks argument types: the caller ID must be a string and item IDs numbers.
local CALLER_ID = ADDON_NAME

local function api()
  return type(Auctionator) == "table" and type(Auctionator.API) == "table" and Auctionator.API.v1 or nil
end

function Source.IsAvailable()
  local v1 = api()
  return type(v1) == "table"
    and (type(v1.GetAuctionPriceByItemLink) == "function" or type(v1.GetAuctionPriceByItemID) == "function")
end

local function addonVersion()
  local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  if not getMetadata then return nil end
  local ok, v = pcall(getMetadata, "Auctionator", "Version")
  return ok and v or nil
end

-- Call v1[byLink](CALLER_ID, link) if we have a link, else v1[byID](CALLER_ID, itemID).
local function ask(v1, byLink, byID, query)
  local fn, arg
  if type(query) == "string" and type(v1[byLink]) == "function" then
    fn, arg = v1[byLink], query
  elseif type(v1[byID]) == "function" then
    fn, arg = v1[byID], (type(query) == "number" and query or ns.ItemIDFromLink(query))
  end
  if not fn or arg == nil then return nil end
  local ok, result = pcall(fn, CALLER_ID, arg)
  if ok and not ns.IsSecret(result) then return result end
  return nil
end

---------------------------------------------------------------------------
-- Daily price history. Auctionator keeps, per item and per day, the lowest price it saw and
-- how many were listed. This is not part of Auctionator.API.v1, so every step is checked and
-- pcall'd: without it the export simply has no history. (Other Forever addons read it the
-- same way: Auctionator.Database:GetPriceHistory(dbKey) after Utilities.DBKeyFromLink.)
---------------------------------------------------------------------------
Source.HISTORY_DAYS = 21

-- The moment Auctionator's day numbers count from (Auctionator.Constants.SCAN_DAY_0), if known.
function Source.ScanDay0()
  local constants = type(Auctionator) == "table" and Auctionator.Constants
  local day0 = type(constants) == "table" and constants.SCAN_DAY_0
  return type(day0) == "number" and day0 or nil
end

local function dbKeysFor(query)
  local utilities = Auctionator.Utilities
  local keys
  if type(query) == "string" and type(utilities) == "table" and type(utilities.DBKeyFromLink) == "function" then
    -- The callback runs at once when the item is cached, which it is for items we've seen.
    pcall(utilities.DBKeyFromLink, query, function(result) keys = result end)
  end
  if type(keys) ~= "table" or #keys == 0 then
    local itemID = type(query) == "number" and query or ns.ItemIDFromLink(query)
    keys = itemID and { tostring(itemID) } or {}
  end
  return keys
end

-- Encoded as "day:lowest:available,..." (newest day first, at most HISTORY_DAYS days).
-- day is Auctionator's day number; the site turns it into a date using scanDay0.
function Source.History(query)
  local database = type(Auctionator) == "table" and Auctionator.Database
  if type(database) ~= "table" or type(database.GetPriceHistory) ~= "function" then return nil end
  for _, dbKey in ipairs(dbKeysFor(query)) do
    local ok, history = pcall(database.GetPriceHistory, database, dbKey)
    if ok and type(history) == "table" and #history > 0 then
      local days = {}
      for _, e in ipairs(history) do
        local day, low = tonumber(e.rawDay), tonumber(e.minSeen)
        if day and low and low > 0 then
          days[#days + 1] = { day = day, low = math.floor(low + 0.5), available = tonumber(e.available) }
        end
      end
      table.sort(days, function(a, b) return a.day > b.day end)
      local parts = {}
      for i = 1, math.min(#days, Source.HISTORY_DAYS) do
        local d = days[i]
        parts[i] = d.available and string.format("%d:%.0f:%d", d.day, d.low, d.available)
          or string.format("%d:%.0f", d.day, d.low)
      end
      if #parts > 0 then return table.concat(parts, ",") end
    end
  end
  return nil
end

-- queries: itemKey -> link (preferred: keeps random suffixes apart) or itemID.
-- Returns the price table for the current auction house, or nil if Auctionator isn't loaded.
function Source.Collect(queries)
  if not Source.IsAvailable() then return nil end
  local v1 = api()
  local prices = {}
  for itemKey, query in pairs(queries) do
    local price = ask(v1, "GetAuctionPriceByItemLink", "GetAuctionPriceByItemID", query)
    if type(price) == "number" and price > 0 then
      local entry = { minBuyout = math.floor(price + 0.5) }
      local age = ask(v1, "GetAuctionAgeByItemLink", "GetAuctionAgeByItemID", query)
      if type(age) == "number" and age >= 0 then entry.ageDays = age end
      local exact = ask(v1, "IsAuctionDataExactByItemLink", "IsAuctionDataExactByItemID", query)
      -- Only worth recording when Auctionator fell back to a different variant's price.
      if exact == false then entry.exact = false end
      entry.history = Source.History(query)
      prices[itemKey] = entry
    end
  end
  return {
    addonVersion = addonVersion(),
    collectedAt = ns.Now(),
    scanDay0 = Source.ScanDay0(),
    prices = prices,
  }
end
