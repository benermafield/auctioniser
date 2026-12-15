# Recommendation engine

> Status: **design draft**. The interface below is a proposal. No strategy has been chosen yet: that's on purpose ([ADR-0004](decisions/0004-pluggable-recommendation-strategies.md)).

## Idea

We don't yet know the best way to recommend auctions, and there probably isn't one best way. So the engine is a **host for interchangeable strategies**:

- A **strategy** is a self-contained module: given candidate items, market data and its own settings, it returns recommendations.
- The **user picks a strategy** in the UI and adjusts its settings. The settings form is generated from the strategy's parameter spec, so a new strategy needs no UI code.
- Later: run several strategies at once and **compare** them, or **compose** them (e.g. one decides *whether* to sell, another decides *how* to price).

## Where it sits in the pipeline

```
Dataset ─► Filters (blacklist, soulbound, …) ─► candidates ─► Strategy.recommend(input, params) ─► Recommendation[]
                         └─► excluded (with reasons) ──────────────────────────────────────────────► shown in UI
```

Strategies only ever see **candidates**. Blacklisting and other exclusions happen earlier, in filters, so every strategy respects them automatically.

## Interfaces (TypeScript, proposed)

```ts
/** A unit of advice for one item. */
interface Recommendation {
  itemKey: string;
  action: 'auction' | 'vendor' | 'keep';      // extensible: 'disenchant', 'craft', …
  /** Present when action === 'auction'. */
  posting?: {
    stackSize: number;
    stackCount: number;
    bidPerUnit: number;                         // copper
    buyoutPerUnit: number;                      // copper
    duration: AuctionDuration;                  // e.g. 'short' | 'medium' | 'long'
  };
  /** Expected money, in copper, after AH cut and deposit (best estimate). */
  expected?: { gross: number; deposit: number; ahCut: number; net: number };
  /** 0–1: how much the strategy trusts this advice (data freshness, sample size…). */
  confidence: number;
  /** Used for sorting. Higher = more worthwhile. Strategy-defined but comparable within a run. */
  score: number;
  /** Human-readable explanation, shown in the UI. Every recommendation must have at least one. */
  reasons: Reason[];
}

interface Reason {
  code: string;           // machine-readable, e.g. 'below-vendor', 'thin-market', 'stale-scan'
  message: string;        // "AH price (1g 20s) is 4× vendor price"
  severity?: 'info' | 'warning';
}

interface StrategyInput {
  dataset: Readonly<Dataset>;                 // merged model: all characters, read-only
  /** Items the active character holds that passed filters, aggregated per itemKey with stacks. */
  candidates: ReadonlyArray<CandidateItem>;
  /** Per itemKey: what every character holds, by location. Lets strategies use alts' bags/banks. */
  holdings: ReadonlyMap<ItemKey, ReadonlyArray<Holding>>;
  /** Market data for the AH the active character uses (never mixed across realms). */
  market: Readonly<MarketView>;
  context: { now: number; character: CharacterKey };
}

interface RecommendationStrategy<P extends Record<string, unknown> = Record<string, unknown>> {
  id: string;                 // stable, kebab-case; used in saved settings and URLs
  name: string;               // shown in the picker
  description: string;        // one paragraph, shown in the picker
  version: number;            // bump when behaviour changes meaningfully
  params: ParamSpec<P>;       // drives the auto-generated settings form + defaults
  /** Data the strategy needs; the UI warns if the snapshot lacks it. */
  requires?: DataRequirement[];   // e.g. 'market.auctionator', 'locations.bank'
  recommend(input: StrategyInput, params: P): Recommendation[];
}

/** Declarative parameter definitions → form fields, validation and defaults. */
type ParamSpec<P> = { [K in keyof P]: ParamDef<P[K]> };
type ParamDef<T> =
  | { kind: 'number'; label: string; default: number; min?: number; max?: number; step?: number; unit?: 'copper' | 'percent' | 'hours'; help?: string }
  | { kind: 'boolean'; label: string; default: boolean; help?: string }
  | { kind: 'select'; label: string; default: string; options: { value: string; label: string }[]; help?: string };
```

## Rules for strategies

1. **Pure and deterministic.** The same input and params always give the same output. No `Date.now()` (use `context.now`), no randomness, no I/O, no storage.
2. **Self-contained.** One folder: `core/recommend/strategies/<id>/` holding `index.ts`, `README.md` (the idea, the params, known weaknesses) and tests.
3. **Use shared helpers** from `core/pricing` for deposits, AH cut and undercutting, so the AH maths lives in one place.
4. **Always explain.** At least one `Reason` per recommendation. Flag low confidence (stale scan, little data) as a warning reason rather than hiding it.
5. **Degrade gracefully.** If an item has no market data, return `keep` with a reason, or skip it. Don't invent a price.
6. **Tested against fixtures.** Each strategy has tests built from `fixtures/` snapshots.

## Multiple characters

The dataset may hold many characters ([ADR-0006](decisions/0006-local-data-library.md)). Recommendations are made **for the active character**, the one standing at the AH, but strategies can see everything:

- `holdings` shows how many of each item every character holds, and where (bags, bank, mail, auctions). Data age is included, so strategies can discount stale data.
- That allows advice like "post 3 stacks, not 1: your bank alt holds 60 more" or "you already have 5 of these listed on another character: hold".
- Possible later actions: `'transfer'` (mail to the poster character), or an "account-wide" view that plans posting across characters.

Strategies that ignore `holdings` still work: it's extra information, not a requirement.

## Registry

```ts
// core/recommend/registry.ts
export const strategies: RecommendationStrategy[] = [baselinePriceVsVendor /*, … */];
```

To add a strategy: create the folder, then add one line to the registry. The UI lists whatever is registered.

## Starter strategies (to prove the plumbing, not final answers)

These are deliberately simple. Their job is to exercise the interface end to end, not to be clever.

| id | Idea | Key params |
|---|---|---|
| `baseline-price-vs-vendor` | If Auctionator's price beats the vendor price by a margin after estimated deposit and AH cut, auction at that price. Otherwise vendor. Prices older than N days get low confidence. | min profit margin %, max price age, duration |
| `undercut-lowest` | Post just under Auctionator's lowest buyout, unless that's below a floor (e.g. vendor price × factor). Then keep. | undercut amount, floor |

Real strategies come later, once we've thought about strategy (see [open-questions.md](open-questions.md)).

## Future directions

- **Compare mode:** run N strategies and show them side by side, with total expected net per strategy.
- **Composition:** split into a *selector* (sell or not) and a *pricer* (how), so users can mix and match.
- **Per-item overrides:** "always post this at X" alongside the blacklist.
- **Web Worker:** move `recommend()` off the main thread if strategies get heavy. Pure functions make this trivial.
- **Strategy settings presets** that can be saved and shared (as text, e.g. a URL fragment, since there's no server).
