-- Strategy parity: the addon's Lua strategies must give the website's results (ADR-0010).
-- fixtures/strategy-parity.lua is generated from the TypeScript strategies (npm run parity:update
-- in web/). Here the Lua port runs on the same cases and settings strings and must match it.
local W = require("wowmock")

local GOLDEN = "fixtures/strategy-parity.lua"
local MONEY_TOLERANCE = 1      -- copper: "within rounding"
local RATIO_TOLERANCE = 1e-5   -- confidence is written rounded to 6 places

-- A fixture file sets AuctioniserDB; read it without touching our globals.
local function loadFixture(name)
  local chunk = assert(loadfile("fixtures/" .. name))
  local env = {}
  setfenv(chunk, env)
  chunk()
  return assert(env.AuctioniserDB, name .. " doesn't set AuctioniserDB")
end

return function(t)
  local check, eq, scenario = t.check, t.eq, t.scenario
  local golden = dofile(GOLDEN)

  -- The addon's code, loaded into a simulated client without logging in (nothing collected).
  local g = W.newGame({ player = { name = "Parity", realm = "Test", faction = "Alliance", money = 0 }, items = {} })
  local R = g.ns.Recommend

  local function near(actual, expected, tolerance, msg)
    check(type(actual) == "number" and math.abs(actual - expected) <= tolerance,
      string.format("%s: expected %s (+/-%s), got %s", msg, tostring(expected), tostring(tolerance), tostring(actual)))
  end

  scenario("parity: parameter specs match the site's", function()
    for id, specs in pairs(golden.params) do
      local s = R.ById(id)
      check(s ~= nil, "strategy " .. id .. " exists in the addon")
      if s then
        eq(#s.params, #specs, id .. ": number of parameters")
        for i, want in ipairs(specs) do
          local have = s.params[i] or {}
          local at = id .. "." .. want.key
          eq(have.key, want.key, at .. ": key (same order)")
          eq(have.kind, want.kind, at .. ": kind")
          eq(have.default, want.default, at .. ": default")
          eq(have.min, want.min, at .. ": min")
          eq(have.max, want.max, at .. ": max")
          if want.options then
            local values = {}
            for j, o in ipairs(have.options or {}) do values[j] = o.value end
            eq(table.concat(values, ","), table.concat(want.options, ","), at .. ": options")
          end
        end
      end
    end
    local ids = {}
    for _, s in ipairs(R.strategies) do ids[#ids + 1] = s.id end
    for _, id in ipairs(ids) do check(golden.params[id] ~= nil, "addon strategy " .. id .. " exists on the site") end
  end)

  scenario("parity: settings strings decode the same way", function()
    for _, want in ipairs(golden.settings) do
      local d = R.DecodeSettings(want.text)
      local at = string.format("%q", want.text)
      eq(d.ok, want.ok, at .. ": ok")
      if want.ok and d.ok then
        eq(d.strategyId, want.strategyId, at .. ": strategy")
        eq(#d.warnings, want.warnings, at .. ": warnings")
        for k, v in pairs(want.params) do eq(d.params[k], v, at .. ": " .. k) end
        for k, v in pairs(d.params) do check(want.params[k] ~= nil, at .. ": unexpected " .. k .. "=" .. tostring(v)) end
      end
    end
    -- And back: what the addon would write decodes to the same params.
    local s = R.ById("flipping")
    local p = R.Defaults(s)
    p.reservePercent, p.duration, p.expectedRelists = 30, "24h", 1.5
    eq(R.EncodeSettings(s, p), "AUC1:flipping:reservePercent=30,duration=24h,expectedRelists=1.5", "encode")
  end)

  for _, c in ipairs(golden.cases) do
    scenario("parity: " .. c.name, function()
      local db = loadFixture(c.fixture)
      local input = R.BuildInput(db, c.character, c.house, c.now)
      check(input ~= nil, "input built")
      local d = R.DecodeSettings(c.settings)
      check(d.ok, "settings decode")
      local result = R.Run(R.ById(d.strategyId), input, d.params)
      local want = c.result

      local notes = {}
      for i, n in ipairs(result.notes) do notes[i] = n.code end
      eq(table.concat(notes, ","), table.concat(want.notes, ","), "notes")
      if want.budget then
        eq(result.budget and result.budget.gold, want.budget.gold, "budget gold")
        eq(result.budget and result.budget.spendable, want.budget.spendable, "budget spendable")
        near(result.budget and result.budget.planned, want.budget.planned, MONEY_TOLERANCE, "budget planned")
      else
        eq(result.budget, nil, "no budget")
      end

      local have = result.recommendations
      local keys, wantKeys = {}, {}
      for i, r in ipairs(have) do keys[i] = r.itemKey end
      for i, r in ipairs(want.recommendations) do wantKeys[i] = r.itemKey end
      eq(table.concat(keys, " "), table.concat(wantKeys, " "), "same items, same order")

      for i, w in ipairs(want.recommendations) do
        local r = have[i]
        if r and r.itemKey == w.itemKey then
          local at = w.itemKey
          eq(r.action, w.action, at .. " action")
          eq(r.buy.quantity, w.quantity, at .. " quantity")
          eq(r.buy.maxUnitPrice, w.maxUnitPrice, at .. " pay at most")
          eq(#r.buy.levels, w.levels, at .. " price levels bought")
          near(r.buy.cost, w.cost, MONEY_TOLERANCE, at .. " cost")
          eq(r.sell.to, w.sellTo, at .. " sell to")
          eq(r.sell.unitPrice, w.sellPrice, at .. " sell price")
          eq(r.sell.duration, w.duration, at .. " duration")
          near(r.expected.revenue, w.revenue, MONEY_TOLERANCE, at .. " revenue")
          near(r.expected.ahCut, w.ahCut, MONEY_TOLERANCE, at .. " AH cut")
          near(r.expected.deposit, w.deposit, MONEY_TOLERANCE, at .. " deposit")
          near(r.expected.profit, w.profit, MONEY_TOLERANCE, at .. " profit")
          if w.reserve ~= nil then near(r.reserve, w.reserve, MONEY_TOLERANCE, at .. " reserve") end
          eq(r.withinBudget, w.withinBudget, at .. " within budget")
          near(r.confidence, w.confidence, RATIO_TOLERANCE, at .. " confidence")
          near(r.score, w.score, 1, at .. " score")
          local codes = {}
          for j, x in ipairs(r.reasons) do codes[j] = x.code end
          eq(table.concat(codes, ","), table.concat(w.reasons, ","), at .. " reasons")
        end
      end
      eq(#g.errors, 0, "no errors")
    end)
  end
end
