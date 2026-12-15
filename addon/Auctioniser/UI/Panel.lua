-- The in-game recommendations panel (ADR-0010). Deliberately simple: the website is the place for
-- deeper analysis and for tuning settings, which are pasted in here as a settings string.
--
-- Built from basic frames and the long-standing templates other WoW: Forever addons use
-- (UIPanelButtonTemplate, UIPanelCloseButton, BackdropTemplate): our own rows, scrolled with the
-- mouse wheel and a plain Slider. No ScrollBox, no dropdowns, no libraries.
local _, ns = ...
local R = ns.Recommend

local Panel = {}
ns.Panel = Panel

local WIDTH, HEIGHT = 800, 500
local ROWS, ROW_HEIGHT = 12, 20
local COLUMNS = {
  { key = "item", title = "Item", width = 230, justify = "LEFT" },
  { key = "action", title = "Action", width = 90, justify = "LEFT" },
  { key = "quantity", title = "Qty", width = 70, justify = "RIGHT" },
  { key = "pay", title = "Pay at most", width = 105, justify = "RIGHT" },
  { key = "sell", title = "Sell at", width = 105, justify = "RIGHT" },
  { key = "profit", title = "Profit", width = 105, justify = "RIGHT" },
}
local WARNING = { 1, 0.6, 0.2 }
local MUTED = { 0.6, 0.6, 0.6 }

local frame, rows, slider, listFrame, settingsFrame, editBox
local widgets = {}
local state = {
  result = nil,      -- the latest strategy result
  running = false,
  offset = 0,
  selected = nil,    -- itemKey
  house = nil,       -- the auction house being looked at
  showSettings = false,
  settingsMessage = nil,
}
Panel.state = state

---------------------------------------------------------------------------
-- Settings (account-wide, in AuctioniserDB.settings)
---------------------------------------------------------------------------
function Panel.Settings()
  local db = ns.db
  db.settings = type(db.settings) == "table" and db.settings or {}
  db.settings.params = type(db.settings.params) == "table" and db.settings.params or {}
  return db.settings
end

local function currentStrategy()
  return R.ById(Panel.Settings().strategyId) or R.strategies[1]
end

-- Apply pasted text: one settings string per line. Returns a message for the panel.
function Panel.ApplySettingsText(text)
  local settings = Panel.Settings()
  local applied, problems = {}, {}
  for line in ((text or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    if line:match("%S") then
      local d = R.DecodeSettings(line)
      if d.ok then
        settings.params[d.strategyId] = d.params
        settings.strategyId = d.strategyId
        applied[#applied + 1] = R.ById(d.strategyId).name
        for _, w in ipairs(d.warnings) do problems[#problems + 1] = w end
      else
        problems[#problems + 1] = d.error
      end
    end
  end
  if #applied == 0 and #problems == 0 then return "Paste a settings string from the website first." end
  local msg = #applied > 0 and ("Settings applied: " .. table.concat(applied, ", ") .. ".") or "Nothing applied."
  if #problems > 0 then msg = msg .. " " .. table.concat(problems, " ") end
  return msg
end

function Panel.ResetSettings()
  local s = currentStrategy()
  Panel.Settings().params[s.id] = nil
  return s.name .. ": back to the default settings."
end

-- "reservePercent=25, minProfit=2g" for what differs from the defaults.
local function describeParams(strategy, params)
  local parts = {}
  for _, def in ipairs(strategy.params) do
    local v = params[def.key]
    if v ~= nil and v ~= def.default then
      local shown = def.unit == "copper" and R.Money(v) or tostring(v)
      if def.unit == "percent" then shown = shown .. "%" end
      parts[#parts + 1] = def.label .. " " .. shown
    end
  end
  return table.concat(parts, ", ")
end

---------------------------------------------------------------------------
-- Which auction house
---------------------------------------------------------------------------
local function houses()
  return R.HousesFor(ns.db, ns.CharacterKey())
end

local function chooseHouse()
  local list = houses()
  local preferred = Panel.Settings().house
  if ns.Buyer.IsAuctionHouseOpen() then preferred = ns.HouseKey() end
  for _, h in ipairs(list) do
    if h == preferred then return h end
  end
  for _, h in ipairs(list) do
    if h == state.house then return h end
  end
  return list[1] or ns.HouseKey()
end

---------------------------------------------------------------------------
-- Running the strategy
---------------------------------------------------------------------------
function Panel.Refresh()
  if not frame or not frame:IsShown() or not ns.db then return end
  state.house = chooseHouse()
  local strategy = currentStrategy()
  local params = Panel.Settings().params[strategy.id]
  local db, characterKey, house = ns.db, ns.CharacterKey(), state.house
  local now = ns.Now()
  local gold = GetMoney and GetMoney()
  if ns.IsSecret(gold) then gold = nil end
  state.running = true
  Panel.Render()
  R.Start(function()
    local input = R.BuildInput(db, characterKey, house, now, tonumber(gold))
    if not input then return { recommendations = {}, notes = { { code = "no-character", message = "This character hasn't been recorded yet." } } } end
    local result = R.Run(strategy, input, params)
    result.strategy = strategy
    result.house = house
    result.scannedAt = input.market.listings and input.market.listings.scannedAt
    return result
  end, function(result, err)
    state.running = false
    if not result then
      ns.ReportError("couldn't work out recommendations", err)
      result = { recommendations = {}, notes = { { code = "error", severity = "warning", message = "Something went wrong working these out (see the error)." } } }
    end
    state.result = result
    state.offset = 0
    local keep
    for _, r in ipairs(result.recommendations) do
      if r.itemKey == state.selected then keep = r end
    end
    if not keep then
      state.selected = nil
      ns.Buyer.Clear()
    end
    Panel.Render()
  end)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function itemName(itemKey)
  local info = ns.db.items[itemKey]
  local name = info and info.name or ("Item " .. itemKey)
  local quality = info and info.quality
  local colours = ITEM_QUALITY_COLORS
  local colour = colours and quality and colours[quality]
  if colour and colour.hex then return colour.hex .. name .. "|r" end
  return name
end

local function age(t)
  if not t then return "none" end
  local d = ns.Now() - t
  if d < 60 then return "just now" end
  if d < 3600 then return math.floor(d / 60) .. " min ago" end
  if d < 86400 then return math.floor(d / 3600) .. " h ago" end
  return math.floor(d / 86400) .. " days ago"
end

local function setColour(fs, colour)
  if colour then fs:SetTextColor(colour[1], colour[2], colour[3]) else fs:SetTextColor(1, 1, 1) end
end

local function selectedRec()
  for _, r in ipairs(state.result and state.result.recommendations or {}) do
    if r.itemKey == state.selected then return r end
  end
  return nil
end

local function cellText(r, key)
  if key == "item" then return itemName(r.itemKey) end
  if key == "action" then return r.sell and r.sell.to == "vendor" and "Buy, vendor" or "Buy, relist" end
  if key == "quantity" then
    local bought = ns.Buyer.bought[r.itemKey]
    if bought and bought > 0 then return bought .. "/" .. r.buy.quantity end
    return tostring(r.buy.quantity)
  end
  if key == "pay" then return R.Money(r.buy.maxUnitPrice) end
  if key == "sell" then return r.sell and R.Money(r.sell.unitPrice) or "" end
  if key == "profit" then return r.expected and R.Money(r.expected.profit) or "" end
  return ""
end

local function renderSummary()
  local result = state.result
  local strategy = currentStrategy()
  widgets.strategy:SetText("Strategy: " .. strategy.name)
  widgets.house:SetText("House: " .. (state.house or "?"))
  if state.running then
    widgets.summary:SetText("Working...")
    return
  end
  local parts = {}
  local budget = result and result.budget
  if budget then
    if budget.gold then parts[#parts + 1] = "Gold " .. R.Money(budget.gold) end
    if budget.spendable and budget.spendable ~= budget.gold then parts[#parts + 1] = "Budget " .. R.Money(budget.spendable) end
    parts[#parts + 1] = "Planned " .. R.Money(budget.planned)
    local profit = 0
    for _, r in ipairs(result.recommendations) do
      if r.withinBudget ~= false and r.expected then profit = profit + r.expected.profit end
    end
    parts[#parts + 1] = "Expected profit " .. R.Money(profit)
  end
  parts[#parts + 1] = "Full scan " .. age(result and result.scannedAt)
  widgets.summary:SetText(table.concat(parts, "   "))
end

local function renderNotes()
  local result = state.result
  local lines, warn = {}, false
  for _, n in ipairs(result and result.notes or {}) do
    if n.code ~= "no-scan" and n.code ~= "stale-scan" then lines[#lines + 1] = n.message end
    if n.severity == "warning" then warn = true end
  end
  local params = Panel.Settings().params[currentStrategy().id]
  local custom = params and describeParams(currentStrategy(), R.Sanitise(currentStrategy(), params)) or ""
  if custom ~= "" then lines[#lines + 1] = "Your settings: " .. custom .. "." end
  widgets.notes:SetText(table.concat(lines, " "))
  setColour(widgets.notes, warn and WARNING or MUTED)
end

-- Auctionator's Full Scan in summary mode can't be used: say so where a scan is asked for.
local function summaryWarning()
  if ns.AuctionatorScan.ReplicateMode() ~= false then return "" end
  return "\n\n|cffff5050Auctionator's Full Scan is in summary mode|r, which only has each item's lowest price. "
    .. ns.AuctionatorScan.SWITCH_HELP
end

-- The big message in the list when there's nothing to show.
local function emptyMessage()
  if state.running then return "" end
  local result = state.result
  for _, n in ipairs(result and result.notes or {}) do
    if n.code == "no-scan" then
      return "No Auctionator Full Scan for " .. (state.house or "this auction house") .. " yet.\n\n"
        .. "Open the Auction House, click Auctionator's Full Scan button and wait for it to finish (a minute or so). "
        .. "This list updates by itself when the scan is recorded." .. summaryWarning()
    end
    if n.code == "stale-scan" then
      return n.message .. "\n\nOpen the Auction House and run Auctionator's Full Scan again." .. summaryWarning()
    end
  end
  if result and #result.recommendations == 0 then
    return "Nothing worth buying in the latest scan with these settings."
  end
  return ""
end

local updatingSlider = false

local function renderRows()
  local recs = state.result and not state.running and state.result.recommendations or {}
  local maxOffset = math.max(0, #recs - ROWS)
  if state.offset > maxOffset then state.offset = maxOffset end
  -- Setting the range or value fires OnValueChanged: ignore that, it's us.
  updatingSlider = true
  slider:SetMinMaxValues(0, maxOffset)
  slider:SetValue(state.offset)
  updatingSlider = false
  slider:SetShown(maxOffset > 0)
  for i, row in ipairs(rows) do
    local r = recs[state.offset + i]
    row.rec = r
    if r then
      for _, col in ipairs(COLUMNS) do
        row.cells[col.key]:SetText(cellText(r, col.key))
        setColour(row.cells[col.key], r.withinBudget == false and MUTED or nil)
      end
      row.selectedTexture:SetShown(r.itemKey == state.selected)
      row:Show()
    else
      row:Hide()
    end
  end
  widgets.empty:SetText(emptyMessage())
end

local function renderBuyBar()
  local r = selectedRec()
  local Buyer = ns.Buyer
  if not r then
    widgets.selected:SetText("Click a row to buy it. Hover over a row for the reasons.")
    widgets.status:SetText("")
    widgets.buy:Hide()
    return
  end
  widgets.selected:SetText(string.format("%s: buy %d at up to %s each%s", itemName(r.itemKey), r.buy.quantity,
    R.Money(r.buy.maxUnitPrice), r.sell and r.sell.to == "auction" and (", relist at " .. R.Money(r.sell.unitPrice)) or ", sell to a vendor"))
  local status = Buyer.status
  if Buyer.note and Buyer.note ~= status then status = Buyer.note .. " " .. status end
  widgets.status:SetText(status)
  setColour(widgets.status, (Buyer.state == "error" or Buyer.state == "poor" or Buyer.state == "none") and WARNING or nil)
  widgets.buy:SetText(Buyer.ButtonLabel())
  widgets.buy:SetEnabled(Buyer.ButtonEnabled())
  widgets.buy:Show()
end

function Panel.Render()
  if not frame then return end
  renderSummary()
  listFrame:SetShown(not state.showSettings)
  settingsFrame:SetShown(state.showSettings)
  if state.showSettings then
    local s = currentStrategy()
    local params = Panel.Settings().params[s.id]
    local custom = params and describeParams(s, R.Sanitise(s, params)) or ""
    widgets.settingsCurrent:SetText(s.name .. " settings in use: " .. (custom ~= "" and custom or "the defaults") .. ".")
    widgets.settingsMessage:SetText(state.settingsMessage or "")
    return
  end
  renderNotes()
  renderRows()
  renderBuyBar()
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------
local function showTooltip(row)
  local r = row.rec
  if not r then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local info = ns.db.items[r.itemKey]
  if info and info.link then
    GameTooltip:SetHyperlink(info.link)
    GameTooltip:AddLine(" ")
  else
    GameTooltip:SetText(itemName(r.itemKey))
  end
  for _, reason in ipairs(r.reasons) do
    local c = reason.severity == "warning" and WARNING or { 1, 1, 1 }
    GameTooltip:AddLine(reason.message, c[1], c[2], c[3], true)
  end
  GameTooltip:AddLine(string.format("Confidence %d%%", R.Round(r.confidence * 100)), MUTED[1], MUTED[2], MUTED[3])
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Building the frame (once, on first open)
---------------------------------------------------------------------------
local function backdropTemplate()
  return BackdropTemplateMixin and "BackdropTemplate" or nil
end

local function applyBackdrop(f, alpha)
  if not f.SetBackdrop then return end
  f:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
  })
  f:SetBackdropColor(0.05, 0.05, 0.07, alpha or 0.95)
  f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
end

local function button(parent, text, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(text)
  return b
end

local function label(parent, font, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

local function scroll(delta)
  state.offset = math.max(0, state.offset - delta * 3)
  renderRows()
end

local function cycleStrategy()
  local current = currentStrategy()
  local list = R.strategies
  for i, s in ipairs(list) do
    if s == current then
      Panel.Settings().strategyId = list[i % #list + 1].id
      break
    end
  end
  state.selected = nil
  ns.Buyer.Clear()
  Panel.Refresh()
end

local function cycleHouse()
  local list = houses()
  if #list < 2 then return end
  for i, h in ipairs(list) do
    if h == state.house then
      Panel.Settings().house = list[i % #list + 1]
      break
    end
  end
  state.selected = nil
  ns.Buyer.Clear()
  Panel.Refresh()
end

local function build()
  frame = CreateFrame("Frame", "AuctioniserPanel", UIParent, backdropTemplate())
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetScript("OnHide", function()
    GameTooltip:Hide()
    -- Never leave a purchase half-done behind a closed window.
    state.selected = nil
    ns.Buyer.Clear()
  end)
  applyBackdrop(frame)
  table.insert(UISpecialFrames, "AuctioniserPanel")
  frame:Hide()

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)

  local title = label(frame, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText("Auctioniser |cff999999v" .. ns.VERSION .. "|r")

  widgets.strategy = button(frame, "Strategy", 190)
  widgets.strategy:SetPoint("TOPLEFT", 14, -40)
  widgets.strategy:SetScript("OnClick", cycleStrategy)
  widgets.house = button(frame, "House", 230)
  widgets.house:SetPoint("LEFT", widgets.strategy, "RIGHT", 6, 0)
  widgets.house:SetScript("OnClick", cycleHouse)
  widgets.settings = button(frame, "Settings", 90)
  widgets.settings:SetPoint("LEFT", widgets.house, "RIGHT", 6, 0)
  widgets.settings:SetScript("OnClick", function()
    state.showSettings = not state.showSettings
    state.settingsMessage = nil
    Panel.Render()
  end)
  widgets.refresh = button(frame, "Refresh", 90)
  widgets.refresh:SetPoint("LEFT", widgets.settings, "RIGHT", 6, 0)
  widgets.refresh:SetScript("OnClick", Panel.Refresh)

  widgets.summary = label(frame, "GameFontHighlight")
  widgets.summary:SetPoint("TOPLEFT", 16, -72)
  widgets.summary:SetWidth(WIDTH - 32)

  widgets.notes = label(frame)
  widgets.notes:SetPoint("TOPLEFT", 16, -90)
  widgets.notes:SetWidth(WIDTH - 32)
  widgets.notes:SetWordWrap(true)

  -- The list
  listFrame = CreateFrame("Frame", nil, frame)
  listFrame:SetPoint("TOPLEFT", 12, -124)
  listFrame:SetSize(WIDTH - 24, (ROWS + 1) * ROW_HEIGHT + 4)
  listFrame:EnableMouseWheel(true)
  listFrame:SetScript("OnMouseWheel", function(_, delta) scroll(delta) end)

  local x = 6
  for _, col in ipairs(COLUMNS) do
    local h = label(listFrame, "GameFontNormalSmall", col.justify)
    h:SetPoint("TOPLEFT", x, 0)
    h:SetWidth(col.width)
    h:SetText(col.title)
    x = x + col.width + 8
  end

  rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, listFrame)
    row:SetSize(WIDTH - 50, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -i * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.selectedTexture = row:CreateTexture(nil, "BACKGROUND")
    row.selectedTexture:SetAllPoints()
    row.selectedTexture:SetColorTexture(1, 0.82, 0, 0.15)
    row.cells = {}
    local cx = 6
    for _, col in ipairs(COLUMNS) do
      local fs = label(row, "GameFontHighlightSmall", col.justify)
      fs:SetPoint("LEFT", cx, 0)
      fs:SetWidth(col.width)
      fs:SetWordWrap(false)
      row.cells[col.key] = fs
      cx = cx + col.width + 8
    end
    row:SetScript("OnClick", function(self)
      if not self.rec then return end
      state.selected = self.rec.itemKey
      ns.Buyer.Select(self.rec, ns.db.items[self.rec.itemKey])
      Panel.Render()
    end)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta) scroll(delta) end)
    rows[i] = row
  end

  slider = CreateFrame("Slider", nil, listFrame)
  slider:SetOrientation("VERTICAL")
  slider:SetPoint("TOPRIGHT", -2, -ROW_HEIGHT)
  slider:SetSize(14, ROWS * ROW_HEIGHT)
  slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  slider:SetScript("OnValueChanged", function(_, value)
    if updatingSlider then return end
    local v = math.floor(value + 0.5)
    if v ~= state.offset then
      state.offset = v
      renderRows()
    end
  end)

  widgets.empty = label(listFrame, "GameFontNormal", "CENTER")
  widgets.empty:SetPoint("TOPLEFT", 40, -ROW_HEIGHT * 3)
  widgets.empty:SetWidth(WIDTH - 100)
  widgets.empty:SetWordWrap(true)

  -- The buy bar
  widgets.selected = label(frame, "GameFontHighlight")
  widgets.selected:SetPoint("BOTTOMLEFT", 16, 58)
  widgets.selected:SetWidth(WIDTH - 250)
  widgets.status = label(frame)
  widgets.status:SetPoint("BOTTOMLEFT", 16, 22)
  widgets.status:SetWidth(WIDTH - 250)
  widgets.status:SetHeight(32)
  widgets.status:SetWordWrap(true)
  widgets.buy = button(frame, "Buy", 210)
  widgets.buy:SetPoint("BOTTOMRIGHT", -16, 18)
  widgets.buy:SetHeight(30)
  widgets.buy:SetScript("OnClick", function()
    ns.Buyer.Click()
    Panel.Render()
  end)

  -- Settings: pasted from the website
  settingsFrame = CreateFrame("Frame", nil, frame)
  settingsFrame:SetPoint("TOPLEFT", 12, -72)
  settingsFrame:SetPoint("BOTTOMRIGHT", -12, 12)
  local help = label(settingsFrame, "GameFontHighlight")
  help:SetPoint("TOPLEFT", 4, 0)
  help:SetWidth(WIDTH - 40)
  help:SetWordWrap(true)
  help:SetText("Tune strategy settings on the website (Recommendations page, Settings), click \"Copy to addon\", "
    .. "then paste here (Ctrl+V) and click Apply. Each line is one strategy's settings.")
  widgets.settingsCurrent = label(settingsFrame)
  widgets.settingsCurrent:SetPoint("TOPLEFT", 4, -40)
  widgets.settingsCurrent:SetWidth(WIDTH - 40)
  widgets.settingsCurrent:SetWordWrap(true)

  local box = CreateFrame("Frame", nil, settingsFrame, backdropTemplate())
  box:SetPoint("TOPLEFT", 0, -80)
  box:SetSize(WIDTH - 24, 110)
  applyBackdrop(box, 1)
  editBox = CreateFrame("EditBox", nil, box)
  editBox:SetPoint("TOPLEFT", 8, -8)
  editBox:SetPoint("BOTTOMRIGHT", -8, 8)
  editBox:SetMultiLine(true)
  editBox:SetAutoFocus(false)
  editBox:SetMaxLetters(4000)
  editBox:SetFontObject(ChatFontNormal)
  editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() editBox:SetFocus() end)
  widgets.editBox = editBox

  local apply = button(settingsFrame, "Apply", 100)
  apply:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -8)
  apply:SetScript("OnClick", function()
    state.settingsMessage = Panel.ApplySettingsText(editBox:GetText())
    editBox:SetText("")
    editBox:ClearFocus()
    Panel.Refresh()
    Panel.Render()
  end)
  local defaults = button(settingsFrame, "Use defaults", 120)
  defaults:SetPoint("LEFT", apply, "RIGHT", 6, 0)
  defaults:SetScript("OnClick", function()
    state.settingsMessage = Panel.ResetSettings()
    Panel.Refresh()
    Panel.Render()
  end)
  local back = button(settingsFrame, "Back to the list", 140)
  back:SetPoint("LEFT", defaults, "RIGHT", 6, 0)
  back:SetScript("OnClick", function()
    state.showSettings = false
    Panel.Render()
  end)
  widgets.settingsMessage = label(settingsFrame)
  widgets.settingsMessage:SetPoint("TOPLEFT", apply, "BOTTOMLEFT", 0, -10)
  widgets.settingsMessage:SetWidth(WIDTH - 40)
  widgets.settingsMessage:SetWordWrap(true)
  settingsFrame:Hide()

  ns.Buyer.onChange = function()
    if frame:IsShown() then Panel.Render() end
  end
  Panel.frame, Panel.rows, Panel.widgets = frame, rows, widgets
end

---------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------
function Panel.Show()
  if not ns.db then return end
  if not frame then build() end
  frame:Show()
  Panel.Refresh()
end

function Panel.Toggle()
  if frame and frame:IsShown() then frame:Hide() else Panel.Show() end
end

function Panel.IsShown()
  return frame ~= nil and frame:IsShown()
end

-- A fresh Full Scan (and its price history) has been recorded.
function Panel.OnScanRecorded()
  if Panel.IsShown() then Panel.Refresh() end
end

-- A button above the Auction House window.
ns.On("AUCTION_HOUSE_SHOW", function()
  if Panel.ahButton then return end
  local ah = AuctionHouseFrame or AuctionFrame
  if not ah then return end
  local b = CreateFrame("Button", nil, ah, "UIPanelButtonTemplate")
  b:SetSize(110, 22)
  b:SetText("Auctioniser")
  b:SetPoint("BOTTOMRIGHT", ah, "TOPRIGHT", 0, 2)
  b:SetScript("OnClick", Panel.Toggle)
  Panel.ahButton = b
end)

ns.On("AUCTION_HOUSE_SHOW", function()
  if Panel.IsShown() then Panel.Refresh() end
end)
