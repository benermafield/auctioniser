-- The player's own active auctions, read while the Auction House is open.
-- Supports both the modern C_AuctionHouse API and the classic owner-list API;
-- which one WoW: Forever uses is still to be confirmed in game.
local _, ns = ...

local function store(items)
  local c = ns.CurrentCharacter()
  c.auctions = { updatedAt = ns.Now(), items = items }
end

local function add(items, link, itemID, count, bid, buyout, timeLeft)
  local itemKey = ns.ItemKeyFor(link, itemID)
  if not itemKey then return end
  items[#items + 1] = {
    itemKey = itemKey,
    count = count or 1,
    bid = (bid and bid > 0) and bid or nil,
    buyout = (buyout and buyout > 0) and buyout or nil,
    timeLeft = timeLeft,
  }
  ns.NoteItem(itemKey, link, itemID)
end

-- Modern API: C_AuctionHouse.GetOwnedAuctionInfo(i) → OwnedAuctionInfo.
function ns.CollectOwnedAuctionsModern()
  local items = {}
  for i = 1, C_AuctionHouse.GetNumOwnedAuctions() or 0 do
    local info = C_AuctionHouse.GetOwnedAuctionInfo(i)
    -- status 0 = active; 1 = sold (awaiting payout), which is no longer for sale.
    if info and (info.status == nil or info.status == 0) then
      local itemID = info.itemKey and info.itemKey.itemID
      add(items, info.itemLink, itemID, info.quantity, info.bidAmount, info.buyoutAmount, info.timeLeft)
    end
  end
  store(items)
end

-- Classic API: GetAuctionItemInfo("owner", i).
function ns.CollectOwnedAuctionsClassic()
  local items = {}
  for i = 1, GetNumAuctionItems("owner") or 0 do
    local _, _, count, _, _, _, _, minBid, _, buyout, bidAmount, _, _, _, _, saleStatus, itemID =
      GetAuctionItemInfo("owner", i)
    if saleStatus ~= 1 then
      local link = GetAuctionItemLink("owner", i)
      local timeLeft = GetAuctionItemTimeLeft and GetAuctionItemTimeLeft("owner", i) or nil
      local bid = (bidAmount and bidAmount > 0) and bidAmount or minBid
      add(items, link, itemID, count, bid, buyout, timeLeft)
    end
  end
  store(items)
end

ns.On("AUCTION_HOUSE_SHOW", function()
  if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions then
    pcall(C_AuctionHouse.QueryOwnedAuctions, {})
  end
end)
ns.On("OWNED_AUCTIONS_UPDATED", function()
  if ns.db and C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions then ns.CollectOwnedAuctionsModern() end
end)
ns.On("AUCTION_OWNED_LIST_UPDATE", function()
  if ns.db and GetNumAuctionItems then ns.CollectOwnedAuctionsClassic() end
end)
