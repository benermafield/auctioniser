/**
 * The recommendation engine's contracts (docs/recommendation-engine.md, ADR-0004).
 * Strategies are pure: same input and params, same output.
 */
import type { Dataset, DatasetCharacter } from '../merge/merge';
import type {
  AuctionScan,
  CharacterKey,
  Copper,
  ItemInfo,
  ItemKey,
  LocationId,
  MarketPrice,
  PriceLevel,
  ServerKey,
  UnixSeconds,
} from '../model/types';
import type { AuctionDuration } from '../pricing/auctionHouse';

export type RecommendationAction = 'auction' | 'vendor' | 'keep' | 'buy';

/** What to buy: every listing up to `maxUnitPrice`. */
export interface BuyPlan {
  quantity: number;
  maxUnitPrice: Copper;
  cost: Copper;
  /** The listings to buy, cheapest first. */
  levels: PriceLevel[];
}

/** How to sell: post on the AH, or sell to a vendor. */
export interface SellPlan {
  to: 'auction' | 'vendor';
  unitPrice: Copper;
  duration?: AuctionDuration;
  stackSize?: number;
  stackCount?: number;
}

/** Expected money, in copper. `profit` = revenue − ahCut − deposit − cost. */
export interface Expected {
  revenue: Copper;
  ahCut: Copper;
  /** Deposits expected to be lost to expired auctions. */
  deposit: Copper;
  /** Money spent buying (0 when selling what you already have). */
  cost: Copper;
  profit: Copper;
}

export interface Reason {
  /** Machine-readable, e.g. 'stale-scan', 'volatile'. */
  code: string;
  message: string;
  severity?: 'info' | 'warning';
}

/** An extra number shown in the recommendation's details. */
export interface Detail {
  label: string;
  value: number;
  format: 'copper' | 'percent' | 'number' | 'days';
}

export interface Recommendation {
  itemKey: ItemKey;
  action: RecommendationAction;
  buy?: BuyPlan;
  sell?: SellPlan;
  expected?: Expected;
  /** For buying strategies: whether it fits the gold budget, taking better-scored ones first. */
  withinBudget?: boolean;
  /** Gold set aside, beyond the cost, e.g. to buy out new undercutting listings. */
  reserve?: Copper;
  /** 0–1: how much the strategy trusts this advice. */
  confidence: number;
  /** Higher = more worthwhile. Comparable within one run. */
  score: number;
  /** At least one. */
  reasons: Reason[];
  details?: Detail[];
}

export interface StrategyResult {
  /** Best first. */
  recommendations: Recommendation[];
  /** Run-level notes: what was considered, what's missing, budget. */
  notes: Reason[];
  /** For buying strategies. */
  budget?: { gold?: Copper; spendable?: Copper; planned: Copper };
}

/** Where some of an item is, for one character. */
export interface Holding {
  character: CharacterKey;
  location: LocationId;
  count: number;
  updatedAt: UnixSeconds;
}

/** Market data for one auction house. Prices from different auction houses are never mixed. */
export interface MarketView {
  serverKey: ServerKey;
  /** The AH's cut of each sale (0.05 faction, 0.15 neutral). */
  cutRate: number;
  prices: Readonly<Record<ItemKey, MarketPrice>>;
  collectedAt?: UnixSeconds;
  /** The latest full scan, if any. */
  listings?: AuctionScan;
}

export interface StrategyInput {
  dataset: Readonly<Dataset>;
  character: Readonly<DatasetCharacter>;
  market: Readonly<MarketView>;
  items: Readonly<Record<ItemKey, ItemInfo>>;
  /** Per itemKey: what every character on this auction house holds, by location. */
  holdings: ReadonlyMap<ItemKey, readonly Holding[]>;
  now: UnixSeconds;
}

export type ParamDef =
  | {
      kind: 'number';
      label: string;
      default: number;
      min?: number;
      max?: number;
      step?: number;
      /** copper: entered in gold. percent: 0–100. */
      unit?: 'copper' | 'percent' | 'days' | 'hours';
      help?: string;
    }
  | { kind: 'boolean'; label: string; default: boolean; help?: string }
  | {
      kind: 'select';
      label: string;
      default: string;
      options: readonly { value: string; label: string }[];
      help?: string;
    };

export type ParamValue = number | boolean | string;
export type ParamSpec = Record<string, ParamDef>;
export type ParamValues<S extends ParamSpec> = {
  [K in keyof S]: S[K] extends { kind: 'number' }
    ? number
    : S[K] extends { kind: 'boolean' }
      ? boolean
      : string;
};

/** Data a strategy needs. The UI explains how to get it when it's missing. */
export type DataRequirement = 'market.prices' | 'market.listings' | 'character.money';

export interface RecommendationStrategy<S extends ParamSpec = ParamSpec> {
  /** Stable, kebab-case: used in saved settings. */
  id: string;
  name: string;
  /** One paragraph, shown in the picker. */
  description: string;
  /** Bump when behaviour changes meaningfully. */
  version: number;
  params: S;
  requires?: DataRequirement[];
  recommend(input: StrategyInput, params: ParamValues<S>): StrategyResult;
}

/**
 * Best first: higher score, then itemKey in plain character order (not locale order, so the
 * addon's Lua port sorts identically).
 */
export function byScore(a: Recommendation, b: Recommendation): number {
  return b.score - a.score || (a.itemKey < b.itemKey ? -1 : a.itemKey > b.itemKey ? 1 : 0);
}
