# Recommendation engine

> Status: **built**: engine, registry, generated settings forms and the Recommendations page. Strategies: [`flipping`](../web/src/core/recommend/strategies/flipping/README.md) and [`vendor-flip`](../web/src/core/recommend/strategies/vendor-flip/README.md). Strategies stay pluggable ([ADR-0004](decisions/0004-pluggable-recommendation-strategies.md)). Both strategies also run in game, ported to Lua ([ADR-0010](decisions/0010-in-game-recommendations.md), [below](#in-game-port-and-parity)).

## Idea

We don't yet know the best way to recommend auctions, and there probably isn't one best way. So the engine is a **host for interchangeable strategies**:

- A **strategy** is a self-contained module: given candidate items, market data and its own settings, it returns recommendations.
- The **user picks a strategy** in the UI and adjusts its settings. The settings form is generated from the strategy's parameter spec, so a new strategy needs no UI code.
- Later: run several strategies at once and **compare** them, or **compose** them (e.g. one decides *whether* to sell, another decides *how* to price).

## Where it sits in the pipeline

```
Dataset ─► buildStrategyInput(character, auction house) ─► Strategy.recommend(input, params) ─► StrategyResult
            (market view, holdings, item info, now)                                            (recommendations + notes + budget)
```

- **Selling strategies** (later) work on what the character holds: `holdings`.
- **Buying strategies** (flipping, vendor flip) work on the market: `market.listings`, the latest full scan.
- Filters (blacklist, soulbound…) will run before strategies once Phase 4 lands. Until then, strategies skip what they can't use themselves.

## Interfaces

The source of truth is [`web/src/core/recommend/types.ts`](../web/src/core/recommend/types.ts). In short:

```ts
interface RecommendationStrategy<S extends ParamSpec> {
  id: string;                 // stable, kebab-case; used in saved settings
  name: string;               // shown in the picker
  description: string;        // one paragraph, shown under the picker
  version: number;            // bump when behaviour changes meaningfully
  params: S;                  // drives the generated settings form, defaults and validation
  requires?: DataRequirement[];   // 'market.prices' | 'market.listings' | 'character.money'
  recommend(input: StrategyInput, params: ParamValues<S>): StrategyResult;
}

interface StrategyInput {
  dataset; character;         // the merged data and the character being advised
  market: MarketView;         // ONE auction house: serverKey, cutRate, prices (+history), listings (full scan)
  items;                      // item info by itemKey
  holdings;                   // itemKey → what every character on this AH holds, by location
  now;                        // never Date.now() inside a strategy
}

interface StrategyResult {
  recommendations: Recommendation[];   // best first
  notes: Reason[];                     // run-level: what was checked, skipped and why, what's missing
  budget?: { gold?; spendable?; planned };
}

interface Recommendation {
  itemKey; action: 'auction' | 'vendor' | 'keep' | 'buy';
  buy?: { quantity; maxUnitPrice; cost; levels };          // the listings to buy, cheapest first
  sell?: { to: 'auction' | 'vendor'; unitPrice; duration?; stackSize?; stackCount? };
  expected?: { revenue; ahCut; deposit; cost; profit };    // copper; profit = revenue − cut − deposit − cost
  withinBudget?: boolean;     // buying strategies: fits the gold, better-scored ones first
  reserve?: Copper;           // gold set aside beyond the cost (e.g. to defend a flip)
  confidence: number;         // 0–1
  score: number;              // sort key, comparable within one run
  reasons: Reason[];          // at least one; warnings for anything shaky
  details?: Detail[];         // extra numbers for the details panel (copper, percent, number, days)
}
```

**Params:** `ParamSpec` is a map of `number` / `boolean` / `select` definitions with label, default, limits, unit (`copper` is entered in gold; `percent` is 0–100) and help text. `ui/components/ParamForm.tsx` turns it into a form; `sanitiseParams` validates saved values (wrong types fall back to defaults, numbers are clamped). Changed settings are saved per strategy in prefs.

## Rules for strategies

1. **Pure and deterministic.** The same input and params always give the same output. No `Date.now()` (use `input.now`), no randomness, no I/O, no storage.
2. **Self-contained.** One folder: `core/recommend/strategies/<id>/` holding `index.ts`, `README.md` (the idea, the params, known weaknesses) and tests.
3. **Use shared helpers:** `core/pricing` for the AH cut and deposits (so the AH rules live in one place), and `core/market/stats` for market value, volatility and listing volume from price history.
4. **Always explain.** At least one `Reason` per recommendation. Flag low confidence (stale scan, little data) as a warning reason rather than hiding it.
5. **Degrade gracefully.** If an item has no market data, return `keep` with a reason, or skip it. Don't invent a price.
6. **Tested.** Unit tests with hand-built inputs (`core/recommend/testing/makeInput.ts`), and every registered strategy runs against the `fixtures/` sample in `core/recommend/fixtures.test.ts`.
7. **Ported, if it runs in game.** A strategy that also runs in the addon must change in both languages together, and the parity tests must pass (see below). Sort ties with `byScore` (plain itemKey order, not `localeCompare`) so both sides agree.

## Multiple characters

The dataset may hold many characters ([ADR-0006](decisions/0006-local-data-library.md)). Recommendations are made **for the active character**, the one standing at the AH, but strategies can see everything:

- `holdings` shows how many of each item every character holds, and where (bags, bank, mail, auctions). Data age is included, so strategies can discount stale data.
- That allows advice like "post 3 stacks, not 1: your bank alt holds 60 more" or "you already have 5 of these listed on another character: hold".
- Possible later actions: `'transfer'` (mail to the poster character), or an "account-wide" view that plans posting across characters.

Strategies that ignore `holdings` still work: it's extra information, not a requirement.

## Registry

```ts
// core/recommend/registry.ts
export const strategies = [flipping, vendorFlip];
```

To add a strategy: create its folder (code, README, tests), then add one line to the registry. The UI lists whatever is registered and generates its settings form.

## Strategies

| id | Idea | Needs |
|---|---|---|
| [`flipping`](../web/src/core/recommend/strategies/flipping/README.md) | Buy listings below the item's usual price (from Auctionator's daily lows), relist at up to that price. Chooses how many of the cheapest listings to buy out, within the gold, with a reserve and headroom to defend against undercutters. | Full scan, price history, gold |
| [`vendor-flip`](../web/src/core/recommend/strategies/vendor-flip/README.md) | Buy listings priced under the vendor price and sell them to a vendor. | Full scan, vendor prices |

Next candidates: selling strategies for what the player holds (`baseline-market-value`: auction or vendor; `undercut-lowest`), which use `holdings` and `market.prices`.

## In-game port and parity

[ADR-0010](decisions/0010-in-game-recommendations.md). The addon runs the same strategies in game, so the player can act at the AH without uploading first. The TypeScript is the reference, and the Lua must match it.

| TypeScript (`web/src/core/`) | Lua (`addon/Auctioniser/Recommend/`) |
|---|---|
| `recommend/registry.ts`, `params.ts` (`sanitiseParams`) | `Engine.lua`: `R.Register`, `R.Defaults`, `R.Sanitise` |
| `recommend/settingsString.ts` | `Engine.lua`: `R.DecodeSettings`, `R.EncodeSettings` |
| `market/stats.ts`, `pricing/auctionHouse.ts` | `Stats.lua` |
| `recommend/input.ts` (`buildStrategyInput`) | `Input.lua`: `R.BuildInput`, from `AuctioniserDB` and the live gold |
| `recommend/strategies/<id>/index.ts` | `Strategies/<Name>.lua`: a table with `id`, `name`, `params`, `run(input, params)` |

**Keeping them in step:**

1. `web/src/core/recommend/parity/cases.ts` lists the cases: a fixture, a character, an auction house, a time and settings. It also lists settings strings to decode, including bad ones.
2. `npm run parity:update` (in `web/`) runs the TypeScript strategies on those cases and writes the results to `fixtures/strategy-parity.lua`. This file is generated: don't edit it by hand.
3. The site test (`parity.test.ts`) fails if the file is out of date with the TypeScript.
4. The addon test (`addon/tests/parity.lua`) runs the Lua on the same cases and fails if it differs. It compares:
   - the parameter specs;
   - the decoded settings;
   - the notes and budget;
   - which items come back, in what order, with the same action, quantity, prices, duration and reason codes;
   - money within 1 copper and confidence within 0.00001.

So the workflow for a strategy change is: change the TypeScript → `npm run parity:update` → review the diff in `fixtures/strategy-parity.lua` → change the Lua until `lua5.1 addon/tests/run.lua` passes. Add a parity case when you add a branch the existing cases don't reach.

**Arithmetic rules for parity:**
- JavaScript's `Math.round` is `floor(x + 0.5)` in Lua (`R.Round`).
- Do sums and products in the same order on both sides.
- Lua's `table.sort` isn't stable, so every Lua sort breaks ties by the original index.

**Settings** are tuned on the site. **Copy to addon** produces a settings string (see [export-format.md](export-format.md#settings-string-site--addon)), which the player pastes into the panel. Both sides decode it with the same rules and clamp it to the same ranges.

**Not ported (yet):** details panels and `Detail` rows. The panel shows reasons and confidence only. Selling strategies will be ported when they exist, with Stage 3 (post buttons).

## Market data available to strategies

| Data | From | Notes |
|---|---|---|
| `market.prices[itemKey].minBuyout`, `ageDays` | Auctionator API v1, items held | Latest lowest price and its age |
| `…history` (on prices and listings) | Auctionator's database | Daily lowest price and quantity listed, up to 21 days. Use `historyStats()` |
| `market.listings` | Auctionator Full Scan | Every buyable listing per item as a price ladder, sellers count, own units |
| `market.cutRate` | `core/pricing` | 5% faction AH, 15% neutral AH |
| `items[itemKey].vendorPrice` | Item info | Needed for deposits (`depositPerUnit`) and vendor decisions. May be missing for scanned items the client hadn't loaded |

There's **no sales data**: nobody knows what actually sold. `historyStats().turnover` (the day-to-day change in quantity listed) is an upper bound on sales, and strategies should say when they lean on it.

## Future directions

- **Compare mode:** run N strategies and show them side by side, with total expected net per strategy.
- **Demand from consecutive scans:** auctions that vanish well before expiring probably sold. That would give flipping a real sales rate.
- **Composition:** split into a *selector* (sell or not) and a *pricer* (how), so users can mix and match.
- **Per-item overrides:** "always post this at X" alongside the blacklist.
- **Web Worker:** move `recommend()` off the main thread if strategies get heavy. Pure functions make this trivial.
- **Strategy settings presets** that can be saved and shared (as text, e.g. a URL fragment, since there's no server).
