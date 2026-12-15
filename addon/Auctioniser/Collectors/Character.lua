-- The current character's details: name, realm, faction, class, level, money.
local _, ns = ...

function ns.CharacterKey()
  return (UnitName("player")) .. "-" .. ns.GetRealm()
end

-- The saved table for the current character (created on first use).
function ns.CurrentCharacter()
  local key = ns.CharacterKey()
  local c = ns.db.characters[key]
  if not c then
    c = { locations = {} }
    ns.db.characters[key] = c
  end
  c.locations = c.locations or {}
  return c
end

-- Auction house this character uses. Matches the website's serverKeyFor().
function ns.ServerKey()
  local faction = UnitFactionGroup("player")
  if faction and faction ~= "" then return ns.GetRealm() .. "-" .. faction end
  return ns.GetRealm()
end

function ns.CollectCharacter()
  local c = ns.CurrentCharacter()
  c.name = UnitName("player")
  c.realm = ns.GetRealm()
  c.faction = UnitFactionGroup("player")
  c.class = select(2, UnitClass("player"))
  c.level = UnitLevel("player")
  local money = GetMoney()
  if not ns.IsSecret(money) then c.money = money end
  c.updatedAt = ns.Now()
end

ns.OnReady(ns.CollectCharacter)
ns.On("PLAYER_MONEY", function() if ns.db then ns.CollectCharacter() end end)
ns.On("PLAYER_LEVEL_UP", function() if ns.db then ns.CollectCharacter() end end)
