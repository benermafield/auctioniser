-- Static item details (name, quality, vendor price, ...) for every itemKey seen.
-- Item data may not be loaded yet right after login: unknown items are requested
-- and filled in when GET_ITEM_INFO_RECEIVED arrives (or at the next refresh).
local _, ns = ...

local pending = {} -- itemKey -> link or itemID to query

local function fill(itemKey, query)
  local info = ns.GetItemInfo(query)
  if not info then
    pending[itemKey] = query
    local itemID = ns.ItemIDFromKey(itemKey)
    if itemID then ns.RequestItemData(itemID) end
    return false
  end
  pending[itemKey] = nil
  ns.db.items[itemKey] = {
    name = info.name,
    link = info.link or (type(query) == "string" and query or nil),
    quality = info.quality,
    itemLevel = info.itemLevel,
    requiredLevel = info.requiredLevel,
    classID = info.classID,
    subclassID = info.subclassID,
    maxStack = info.maxStack,
    -- 0 means "can't be sold to a vendor": leave it out (absent, not zero).
    vendorPrice = (info.sellPrice and info.sellPrice > 0) and info.sellPrice or nil,
    bindType = info.bindType,
    icon = info.icon,
  }
  return true
end

-- Called by collectors for every item they see. Cheap when already known.
-- Item details are refreshed once per session, so renamed or updated items catch up.
local refreshedThisSession = {}
function ns.NoteItem(itemKey, link, itemID)
  if refreshedThisSession[itemKey] then return end
  if fill(itemKey, link or itemID or ns.ItemIDFromKey(itemKey)) then
    refreshedThisSession[itemKey] = true
  end
end

function ns.RetryPendingItems()
  for itemKey, query in pairs(pending) do
    if fill(itemKey, query) then refreshedThisSession[itemKey] = true end
  end
end

function ns.PendingItemCount()
  local n = 0
  for _ in pairs(pending) do n = n + 1 end
  return n
end

ns.On("GET_ITEM_INFO_RECEIVED", function(itemID, success)
  if success == false or not ns.db then return end
  for itemKey, query in pairs(pending) do
    if ns.ItemIDFromKey(itemKey) == itemID and fill(itemKey, query) then
      refreshedThisSession[itemKey] = true
    end
  end
end)
