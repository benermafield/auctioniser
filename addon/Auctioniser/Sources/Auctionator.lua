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
      prices[itemKey] = entry
    end
  end
  return {
    addonVersion = addonVersion(),
    collectedAt = ns.Now(),
    prices = prices,
  }
end
