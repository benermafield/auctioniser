-- Thin wrappers over game APIs: prefer the modern namespaced APIs
-- (C_Container, C_Item) that WoW: Forever uses, with fallbacks to the older
-- globals. Everything is pcall-guarded: a missing API means "no data", not an error.
local _, ns = ...

function ns.Now()
  return time()
end

-- In combat some values can be "secret" (unreadable by addons).
function ns.IsSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) and true or false
end

function ns.InCombat()
  return InCombatLockdown ~= nil and InCombatLockdown() and true or false
end

---------------------------------------------------------------------------
-- Containers
---------------------------------------------------------------------------
function ns.GetContainerNumSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then
    local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
    return ok and tonumber(n) or 0
  end
  if GetContainerNumSlots then
    local ok, n = pcall(GetContainerNumSlots, bag)
    return ok and tonumber(n) or 0
  end
  return 0
end

-- Returns { itemID, count, link, bound } or nil for an empty slot.
function ns.GetContainerItem(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if not ok or type(info) ~= "table" or not info.itemID then return nil end
    return {
      itemID = info.itemID,
      count = info.stackCount or 1,
      link = info.hyperlink,
      bound = (info.isBound or info.isAccountBound) and true or false,
    }
  end
  if GetContainerItemInfo then
    local ok, _, count, _, _, _, _, link, _, _, itemID, bound = pcall(GetContainerItemInfo, bag, slot)
    if not ok or not link then return nil end
    return {
      itemID = itemID or ns.ItemIDFromLink(link),
      count = count or 1,
      link = link,
      bound = bound and true or false,
    }
  end
  return nil
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
-- Returns a table of item details, or nil if the client hasn't loaded the item yet.
function ns.GetItemInfo(linkOrID)
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not fn then return nil end
  local ok, name, link, quality, itemLevel, requiredLevel, _, _, maxStack, _, icon, sellPrice, classID, subclassID, bindType =
    pcall(fn, linkOrID)
  if not ok or not name then return nil end
  return {
    name = name,
    link = link,
    quality = quality,
    itemLevel = itemLevel,
    requiredLevel = requiredLevel,
    maxStack = maxStack,
    icon = icon,
    sellPrice = sellPrice,
    classID = classID,
    subclassID = subclassID,
    bindType = bindType,
  }
end

function ns.RequestItemData(itemID)
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, itemID)
  end
end

---------------------------------------------------------------------------
-- Player
---------------------------------------------------------------------------
function ns.GetRealm()
  local realm = GetRealmName and GetRealmName() or ""
  if realm == nil or realm == "" then
    -- Forever can report an empty realm name.
    realm = "Forever"
  end
  return realm
end

function ns.After(seconds, fn)
  if C_Timer and C_Timer.After then
    C_Timer.After(seconds, fn)
  else
    fn()
  end
end
