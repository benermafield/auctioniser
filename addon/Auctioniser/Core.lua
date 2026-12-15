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

-- Errors go to the game's error handler, which shows nothing unless Lua errors are turned on
-- (or BugSack is installed). So each distinct error is also said once in chat, or a failure
-- would look like the addon simply not responding.
local reported = {}
function ns.ReportError(what, err)
  geterrorhandler()(err)
  local text = tostring(err)
  if reported[text] then return end
  reported[text] = true
  ns.Print("|cffff5050" .. what .. ":|r " .. text)
end

---------------------------------------------------------------------------
-- Events: several modules may listen to the same event. Each handler runs
-- in pcall so one failing collector can't stop the others; errors are
-- reported (ns.ReportError) so they're visible.
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}

-- The addon is written for both modern and older clients, so some events don't exist on a
-- given client. Registering one of those is an error in the game, so it's skipped instead
-- (returns false): its handler simply never runs.
local unknown = {}
function ns.On(event, fn)
  if unknown[event] then return false end
  if not handlers[event] then
    if not pcall(frame.RegisterEvent, frame, event) then
      unknown[event] = true
      return false
    end
    handlers[event] = {}
  end
  table.insert(handlers[event], fn)
  return true
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then ns.ReportError("error handling " .. event, err) end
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
    if not ok then ns.ReportError("error starting up", err) end
  end
end)

---------------------------------------------------------------------------
-- Spreading work over frames. Long loops call ns.Yield(); inside a job started with
-- ns.StartJob that pauses until the next frame once the slice has used its time. Elsewhere
-- (tests, one-off calls) it does nothing. WoW stops any script that runs too long in one
-- frame, and a big auction house has well over 100,000 auctions.
---------------------------------------------------------------------------
ns.SLICE_MS = 8          -- per frame, when the client has a millisecond clock
ns.SLICE_STEPS = 200     -- per frame, otherwise

local sliceStart, steps = 0, 0
local generations = {}

function ns.Yield()
  if not coroutine.running() then return end
  steps = steps + 1
  if debugprofilestop then
    if debugprofilestop() - sliceStart < ns.SLICE_MS then return end
  elseif steps < ns.SLICE_STEPS then
    return
  end
  coroutine.yield()
end

-- Run job() over as many frames as it needs, then onDone(result) or onDone(nil, err).
-- Jobs are named: starting a job abandons the previous one of the same name.
function ns.StartJob(name, job, onDone)
  local mine = (generations[name] or 0) + 1
  generations[name] = mine
  local co = coroutine.create(job)
  local function step()
    if generations[name] ~= mine then return end
    steps = 0
    sliceStart = debugprofilestop and debugprofilestop() or 0
    local ok, result = coroutine.resume(co)
    if not ok then
      onDone(nil, result)
    elseif coroutine.status(co) == "dead" then
      onDone(result)
    else
      ns.After(0, step)
    end
  end
  step()
end
