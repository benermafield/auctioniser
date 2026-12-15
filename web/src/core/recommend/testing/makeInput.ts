/** Test helper: a StrategyInput built by hand. */
import { emptyDataset, type DatasetCharacter } from '../../merge/merge';
import type { DailyPrice, ItemInfo, ItemListings, PriceLevel } from '../../model/types';
import type { Holding, StrategyInput } from '../types';

export const NOW = 1_765_800_000;
const DAY = 86400;

/** Daily lows (and optional listed quantities), newest first, ending today. */
export function history(lows: number[], available?: number[]): DailyPrice[] {
  return lows.map((minBuyout, i) => ({ day: NOW - i * DAY - 3600, minBuyout, available: available?.[i] }));
}

export function ladder(...levels: [unitPrice: number, quantity: number][]): PriceLevel[] {
  return levels.map(([unitPrice, quantity]) => ({ unitPrice, quantity, auctions: 1 }));
}

export function listing(levels: PriceLevel[], extra: Partial<ItemListings> = {}): ItemListings {
  return {
    levels,
    quantity: levels.reduce((n, l) => n + l.quantity, 0),
    auctions: levels.length,
    ...extra,
  };
}

export function makeInput(opts: {
  items: Record<string, ItemListings>;
  info?: Record<string, Partial<ItemInfo>>;
  money?: number;
  scannedAt?: number;
  serverKey?: string;
  holdings?: Record<string, Holding[]>;
}): StrategyInput {
  const character: DatasetCharacter = {
    key: 'Thandrel-Stonemere',
    name: 'Thandrel',
    realm: 'Stonemere',
    faction: 'Alliance',
    money: opts.money,
    updatedAt: NOW,
    importId: 'test',
    locations: {},
  };
  const items: Record<string, ItemInfo> = {};
  for (const key of Object.keys(opts.items)) {
    items[key] = { itemKey: key, name: `Item ${key}`, vendorPrice: 100, ...opts.info?.[key] };
  }
  const serverKey = opts.serverKey ?? 'Stonemere-Alliance';
  return {
    dataset: { ...emptyDataset(), characters: [character] },
    character,
    items,
    market: {
      serverKey,
      cutRate: serverKey.endsWith('-Neutral') ? 0.15 : 0.05,
      prices: {},
      listings: { scannedAt: opts.scannedAt ?? NOW - 600, items: opts.items },
    },
    holdings: new Map(Object.entries(opts.holdings ?? {})),
    now: NOW,
  };
}
