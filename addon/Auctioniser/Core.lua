-- Auctioniser: namespace, saved data, event dispatch, chat output.
-- Gathers facts into AuctioniserDB for the website (see docs/export-format.md).
-- Recommend/ and UI/ add the simple in-game panel (docs/decisions/0010).
local ADDON_NAME, ns = ...

ns.ADDON_NAME = ADDON_NAME
ns.SCHEMA_VERSION = 1
ns.WEBSITE = "https://benermafield.github.io/auctioniser/"

local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.VERSION = (getMetadata and getMetadata(ADDON_NAME, "Version")) or "dev"

---------------------------------------------------------------------------
-- Chat output
---------------------------------------------------------------------------
function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffe0b354Auctioniser|r: " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Events: several modules may listen to the same event. Each handler runs
-- in pcall so one failing collector can't stop the others; errors still go
-- to the game's error handler so they're visible.
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then geterrorhandler()(err) end
  end
end)

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
function ns.InitDB()
  local db = AuctioniserDB
  if type(db) ~= "table" or type(db.schemaVersion) ~= "number" or db.schemaVersion > ns.SCHEMA_VERSION then
    -- Missing, damaged, or written by a newer addon version we can't safely
    -- update in place: start afresh. (The website keeps older uploads.)
    db = {}
  end
  -- Future: migrate older schemaVersion values here, one step at a time.
  db.schemaVersion = ns.SCHEMA_VERSION
  db.addonVersion = ns.VERSION
  db.characters = db.characters or {}
  db.items = db.items or {}
  db.market = db.market or {}
  AuctioniserDB = db
  ns.db = db
end

-- Modules register "ready" callbacks that run once the saved data is loaded
-- and the player is in the world.
local readyCallbacks = {}
function ns.OnReady(fn)
  table.insert(readyCallbacks, fn)
end

ns.On("ADDON_LOADED", function(name)
  if name == ADDON_NAME then ns.InitDB() end
end)

ns.On("PLAYER_LOGIN", function()
  if not ns.db then ns.InitDB() end
  for i = 1, #readyCallbacks do
    local ok, err = pcall(readyCallbacks[i])
    if not ok then geterrorhandler()(err) end
  end
end)
