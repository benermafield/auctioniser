-- Bags (always readable) and bank (only while the bank is open).
local _, ns = ...

-- Backpack + equipped bags (+ reagent bag if the client has one).
function ns.BagIDs()
  local ids = { 0 }
  local n = math.min(tonumber(NUM_BAG_SLOTS) or 4, 6)
  for i = 1, n do ids[#ids + 1] = i end
  local reagentBag = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if type(reagentBag) == "number" and reagentBag > n then ids[#ids + 1] = reagentBag end
  return ids
end

-- Bank containers. Newer clients use character bank tabs; older ones use
-- BANK_CONTAINER plus numbered bank bags.
function ns.BankIDs()
  local ids, seen = {}, {}
  local function add(id)
    if type(id) == "number" and not seen[id] then
      seen[id] = true
      ids[#ids + 1] = id
    end
  end
  local bi = Enum and Enum.BagIndex
  local tabs = tonumber(NUM_CHARACTER_BANK_SLOTS)
  if bi and type(bi.CharacterBankTab_1) == "number" and tabs then
    add(bi.Characterbanktab)
    for i = 0, tabs - 1 do add(bi.CharacterBankTab_1 + i) end
  else
    add(BANK_CONTAINER or -1)
    local first = (tonumber(NUM_BAG_SLOTS) or 4) + 1
    for i = first, first + (tonumber(NUM_BANKBAGSLOTS) or 0) - 1 do add(i) end
    add(REAGENTBANK_CONTAINER)
  end
  return ids
end

-- One entry per slot (not aggregated: stack sizes matter for posting).
local function scan(bagIDs)
  local items = {}
  for _, bag in ipairs(bagIDs) do
    for slot = 1, ns.GetContainerNumSlots(bag) do
      local item = ns.GetContainerItem(bag, slot)
      if item and not ns.IsSecret(item.itemID) then
        local itemKey = ns.ItemKeyFor(item.link, item.itemID)
        if itemKey then
          items[#items + 1] = { itemKey = itemKey, count = item.count, bound = item.bound }
          ns.NoteItem(itemKey, item.link, item.itemID)
        end
      end
    end
  end
  return items
end

local function store(location, items)
  local c = ns.CurrentCharacter()
  c.locations[location] = { updatedAt = ns.Now(), items = items }
end

local bankOpen = false
local dirtyAfterCombat = false

function ns.CollectBags()
  if ns.InCombat() then
    dirtyAfterCombat = true
    return
  end
  store("bags", scan(ns.BagIDs()))
end

function ns.CollectBank()
  if not bankOpen then return end
  if ns.InCombat() then
    dirtyAfterCombat = true
    return
  end
  store("bank", scan(ns.BankIDs()))
end

ns.OnReady(ns.CollectBags)
ns.On("BAG_UPDATE_DELAYED", function()
  if not ns.db then return end
  ns.CollectBags()
  ns.CollectBank()
end)
ns.On("PLAYER_REGEN_ENABLED", function()
  if dirtyAfterCombat and ns.db then
    dirtyAfterCombat = false
    ns.CollectBags()
    ns.CollectBank()
  end
end)
ns.On("BANKFRAME_OPENED", function()
  bankOpen = true
  -- Bank contents can arrive a moment after the frame opens.
  ns.CollectBank()
  ns.After(1, ns.CollectBank)
end)
ns.On("PLAYERBANKSLOTS_CHANGED", function() ns.CollectBank() end)
ns.On("BANKFRAME_CLOSED", function()
  -- Last chance to read it before it becomes unavailable.
  ns.CollectBank()
  bankOpen = false
end)
