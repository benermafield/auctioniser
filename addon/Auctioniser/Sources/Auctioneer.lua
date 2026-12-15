-- Market data from Auctioneer (Auc-Advanced), through its public API.
-- We call AucAdvanced.API.GetMarketValue, as other WoW: Forever addons do.
-- We never read Auctioneer's own saved files (ADR-0003).
local _, ns = ...

local Auctioneer = {}
ns.Auctioneer = Auctioneer

function Auctioneer.IsAvailable()
  return type(AucAdvanced) == "table"
    and type(AucAdvanced.API) == "table"
    and type(AucAdvanced.API.GetMarketValue) == "function"
end

local function addonVersion()
  local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  if not getMetadata then return nil end
  local ok, v = pcall(getMetadata, "Auc-Advanced", "Version")
  return ok and v or nil
end

-- Auctioneer's own name for the current auction house, recorded for reference.
local function auctioneerServerKey()
  if type(AucAdvanced.GetFaction) ~= "function" then return nil end
  local ok, key = pcall(AucAdvanced.GetFaction)
  return (ok and type(key) == "string") and key or nil
end

-- queries: itemKey -> link (preferred: keeps random suffixes apart) or itemID.
-- Returns the market table for the current auction house, or nil if unavailable.
function Auctioneer.Collect(queries)
  if not Auctioneer.IsAvailable() then return nil end
  local prices = {}
  for itemKey, query in pairs(queries) do
    local ok, price, seen = pcall(AucAdvanced.API.GetMarketValue, query)
    if ok and type(price) == "number" and price > 0 and not ns.IsSecret(price) then
      prices[itemKey] = {
        marketValue = math.floor(price + 0.5),
        seenCount = (type(seen) == "number" and seen > 0) and seen or nil,
      }
    end
  end
  return {
    addonVersion = addonVersion(),
    auctioneerServerKey = auctioneerServerKey(),
    collectedAt = ns.Now(),
    prices = prices,
  }
end
