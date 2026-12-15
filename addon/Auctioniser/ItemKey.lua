-- itemKey: our stable item identifier (docs/export-format.md#item-identity).
--   "<itemID>"            most items
--   "<itemID>:<suffixID>" random-suffix items ("... of the Owl")
-- Enchants, gems and unique IDs are ignored: the AH treats those copies alike.
local _, ns = ...

-- Split "item:a:b:c" into its fields (empty fields kept as "").
local function itemFields(link)
  if type(link) ~= "string" then return nil end
  local itemString = link:match("item:([%-%d:]+)")
  if not itemString then return nil end
  local fields = {}
  for f in (itemString .. ":"):gmatch("([^:]*):") do
    fields[#fields + 1] = f
  end
  return fields
end

function ns.ItemIDFromLink(link)
  local fields = itemFields(link)
  return fields and tonumber(fields[1]) or nil
end

-- Field 7 (after itemID, enchant and four gems) is the random suffix ID.
function ns.ItemKeyFromLink(link)
  local fields = itemFields(link)
  if not fields then return nil end
  local itemID = tonumber(fields[1])
  if not itemID then return nil end
  local suffix = tonumber(fields[7])
  if suffix and suffix ~= 0 then
    return string.format("%d:%d", itemID, suffix)
  end
  return string.format("%d", itemID)
end

-- Best key we can make from what a slot gives us.
function ns.ItemKeyFor(link, itemID)
  return ns.ItemKeyFromLink(link) or (itemID and string.format("%d", itemID)) or nil
end

-- itemID part of an itemKey.
function ns.ItemIDFromKey(itemKey)
  return tonumber((itemKey:match("^(%d+)")))
end
