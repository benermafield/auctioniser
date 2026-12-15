-- Strategy input from AuctioniserDB: the same view the website builds from an uploaded file
-- (web/src/core/model/normalise.ts, marketCodec.ts and recommend/input.ts), for one character at
-- one auction house.
local _, ns = ...
local R = ns.Recommend

local DAY = 86400
local STACK_LOCATIONS = { "bags", "bank", "mail" }

local function fields(text, sep)
  local out = {}
  for f in (text .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = f end
  return out
end

local function finite(s)
  local n = tonumber(s)
  if n and n == n and n ~= math.huge and n ~= -math.huge then return n end
  return nil
end

-- Sort keeping the original order on ties (JavaScript's sort is stable, Lua's isn't).
local function stableSort(list, less)
  for i, x in ipairs(list) do x._i = i end
  table.sort(list, function(a, b)
    if less(a, b) then return true end
    if less(b, a) then return false end
    return a._i < b._i
  end)
  for _, x in ipairs(list) do x._i = nil end
end

-- "unitPrice:quantity:auctions,..." -> levels, cheapest first. Malformed parts are skipped.
function R.DecodeLadder(text)
  local levels = {}
  for _, part in ipairs(fields(text or "", ",")) do
    local f = fields(part, ":")
    local p, q, a = finite(f[1]), finite(f[2]), finite(f[3])
    if p and q and p > 0 and q > 0 then
      levels[#levels + 1] = { unitPrice = p, quantity = q, auctions = (a and a > 0) and a or 1 }
    end
  end
  stableSort(levels, function(x, y) return x.unitPrice < y.unitPrice end)
  return levels
end

-- "day:lowest[:available],..." -> raw days (Auctionator day numbers), newest first.
function R.DecodeHistory(text)
  local days = {}
  for _, part in ipairs(fields(text, ",")) do
    local f = fields(part, ":")
    local d, low, avail = finite(f[1]), finite(f[2]), finite(f[3])
    if d and low and low > 0 then
      local entry = { day = d, minBuyout = low }
      if avail and avail >= 0 then entry.available = avail end
      days[#days + 1] = entry
    end
  end
  stableSort(days, function(a, b) return a.day > b.day end)
  return days
end

-- Auctionator day numbers -> unix seconds: exact with scanDay0, else the newest day is taken to be
-- the day of `reference`.
local function dayClock(scanDay0, newestDay, reference)
  return function(day)
    if scanDay0 then return scanDay0 + day * DAY end
    return math.floor(reference / DAY) * DAY - (newestDay - day) * DAY
  end
end

local function serverKeyOf(c)
  if c.faction then return c.realm .. "-" .. c.faction end
  return c.realm
end
R.ServerKeyOf = serverKeyOf

-- The auction houses a character can use that we have data for: its faction's, then the neutral one.
function R.HousesFor(db, characterKey)
  local c = db.characters and db.characters[characterKey]
  if not c then return {} end
  local houses = {}
  local markets = db.market and db.market.auctionator or {}
  for _, key in ipairs({ serverKeyOf(c), c.realm .. "-Neutral" }) do
    if markets[key] then houses[#houses + 1] = key end
  end
  return houses
end

-- Market data for one auction house, decoded. Histories need a first pass to find the newest day.
local function marketView(db, houseKey, yield)
  local raw = db.market and db.market.auctionator and db.market.auctionator[houseKey]
  local view = { serverKey = houseKey, cutRate = R.Fees.CutRate(houseKey), prices = {} }
  if type(raw) ~= "table" then return view end
  view.collectedAt = tonumber(raw.collectedAt)

  local histories = {}
  local function readHistory(o, target)
    if type(o.history) == "string" and o.history ~= "" then
      histories[#histories + 1] = { target = target, days = R.DecodeHistory(o.history) }
    end
  end

  for itemKey, p in pairs(type(raw.prices) == "table" and raw.prices or {}) do
    if type(p) == "table" then
      local price = { minBuyout = tonumber(p.minBuyout), ageDays = tonumber(p.ageDays) }
      readHistory(p, price)
      view.prices[itemKey] = price
      yield()
    end
  end

  local listings = raw.listings
  if type(listings) == "table" then
    local scan = { scannedAt = tonumber(listings.scannedAt) or 0, auctions = tonumber(listings.auctions), items = {} }
    for itemKey, e in pairs(type(listings.items) == "table" and listings.items or {}) do
      if type(e) == "table" then
        local levels = R.DecodeLadder(type(e.ladder) == "string" and e.ladder or "")
        local quantity, auctions = 0, 0
        for _, l in ipairs(levels) do
          quantity = quantity + l.quantity
          auctions = auctions + l.auctions
        end
        local item = {
          levels = levels,
          quantity = tonumber(e.quantity) or quantity,
          auctions = tonumber(e.auctions) or auctions,
          levelCount = tonumber(e.levels),
          sellers = tonumber(e.sellers),
          own = tonumber(e.own),
        }
        readHistory(e, item)
        scan.items[itemKey] = item
        yield()
      end
    end
    view.listings = scan
  end

  local newestDay = 0
  for _, h in ipairs(histories) do
    for _, d in ipairs(h.days) do
      if d.day > newestDay then newestDay = d.day end
    end
  end
  local reference = view.collectedAt or (view.listings and view.listings.scannedAt) or tonumber(db.exportedAt) or 0
  local clock = dayClock(tonumber(raw.scanDay0), newestDay, reference)
  for _, h in ipairs(histories) do
    if #h.days > 0 then
      local out = {}
      for i, d in ipairs(h.days) do
        out[i] = { day = clock(d.day), minBuyout = d.minBuyout, available = d.available }
      end
      h.target.history = out
    end
    yield()
  end
  return view
end

-- Units of each item held by every character on the same realm and faction: bags, bank and mail
-- (not soulbound), plus their own auctions.
local function holdingsFor(db, me)
  local held = {}
  local function add(itemKey, n)
    held[itemKey] = (held[itemKey] or 0) + n
  end
  local myServer = serverKeyOf(me)
  for _, c in pairs(db.characters) do
    if type(c) == "table" and c.realm and serverKeyOf(c) == myServer then
      for _, loc in ipairs(STACK_LOCATIONS) do
        local data = c.locations and c.locations[loc]
        for _, s in ipairs(data and data.items or {}) do
          if not s.bound and s.itemKey then add(s.itemKey, tonumber(s.count) or 0) end
        end
      end
      for _, a in ipairs(c.auctions and c.auctions.items or {}) do
        if a.itemKey then add(a.itemKey, tonumber(a.count) or 0) end
      end
    end
  end
  return held
end

-- input = { character, market, items, holdings, now }. money overrides the stored gold (the panel
-- passes the live GetMoney()). Returns nil if the character isn't known.
function R.BuildInput(db, characterKey, houseKey, now, money)
  local c = db.characters and db.characters[characterKey]
  if type(c) ~= "table" then return nil end
  local character = {
    key = characterKey,
    name = c.name,
    realm = c.realm,
    faction = c.faction,
    money = money or tonumber(c.money),
  }
  return {
    character = character,
    market = marketView(db, houseKey, R.Yield),
    items = db.items or {},
    holdings = holdingsFor(db, c),
    now = now,
  }
end
