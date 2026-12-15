/**
 * Derive the rows of the Items view from a Dataset: one row per item, with counts
 * per location and per character, and market data for the relevant auction house.
 */
import type { Dataset, DatasetCharacter } from '../merge/merge';
import type { CharacterKey, ItemInfo, ItemKey, LocationId, MarketPrice, UnixSeconds } from '../model/types';
import { marketId, serverKeyFor, STACK_LOCATIONS } from '../model/types';

export interface Holding {
  itemKey: ItemKey;
  characterKey: CharacterKey;
  location: LocationId;
  count: number;
  bound: boolean;
  updatedAt: UnixSeconds;
}

export interface ItemRow {
  itemKey: ItemKey;
  info?: ItemInfo;
  total: number;
  byLocation: Record<LocationId, number>;
  byCharacter: Record<CharacterKey, number>;
  /** Some or all of the copies are soulbound. */
  bound: boolean;
  /** Auctionator price for the auction house of the character(s) holding it. */
  market?: MarketPrice;
  /** How old that price is today, in days (its age when read + days since). */
  priceAgeDays?: number;
  /** Holders are on different auction houses, so there's no single market price. */
  multipleMarkets: boolean;
  holdings: Holding[];
}

/** Every holding of every item, across all characters. */
export function allHoldings(dataset: Dataset): Holding[] {
  const out: Holding[] = [];
  for (const c of dataset.characters) {
    for (const loc of STACK_LOCATIONS) {
      const data = c.locations[loc];
      if (!data) continue;
      for (const s of data.items) {
        out.push({
          itemKey: s.itemKey,
          characterKey: c.key,
          location: loc,
          count: s.count,
          bound: s.bound,
          updatedAt: data.updatedAt,
        });
      }
    }
    if (c.auctions) {
      for (const a of c.auctions.items) {
        out.push({
          itemKey: a.itemKey,
          characterKey: c.key,
          location: 'auctions',
          count: a.count,
          bound: false,
          updatedAt: c.auctions.updatedAt,
        });
      }
    }
  }
  return out;
}

export function buildItemRows(
  dataset: Dataset,
  character: CharacterKey | 'all',
  now: UnixSeconds,
): ItemRow[] {
  const chars = new Map<CharacterKey, DatasetCharacter>(dataset.characters.map((c) => [c.key, c]));
  const rows = new Map<ItemKey, ItemRow>();

  for (const h of allHoldings(dataset)) {
    if (character !== 'all' && h.characterKey !== character) continue;
    let row = rows.get(h.itemKey);
    if (!row) {
      row = {
        itemKey: h.itemKey,
        info: dataset.items[h.itemKey],
        total: 0,
        byLocation: { bags: 0, bank: 0, mail: 0, auctions: 0 },
        byCharacter: {},
        bound: false,
        multipleMarkets: false,
        holdings: [],
      };
      rows.set(h.itemKey, row);
    }
    row.total += h.count;
    row.byLocation[h.location] += h.count;
    row.byCharacter[h.characterKey] = (row.byCharacter[h.characterKey] ?? 0) + h.count;
    row.bound ||= h.bound;
    row.holdings.push(h);
  }

  for (const row of rows.values()) {
    const serverKeys = new Set(
      Object.keys(row.byCharacter).map((k) => {
        const c = chars.get(k);
        return c ? serverKeyFor(c) : '';
      }),
    );
    if (serverKeys.size === 1) {
      const [serverKey] = [...serverKeys];
      const market = dataset.markets[marketId({ source: 'auctionator', serverKey: serverKey! })];
      row.market = market?.prices[row.itemKey];
      if (row.market?.ageDays !== undefined && market?.collectedAt !== undefined) {
        row.priceAgeDays = row.market.ageDays + Math.max(0, Math.floor((now - market.collectedAt) / 86400));
      }
    } else {
      row.multipleMarkets = true;
    }
  }

  return [...rows.values()];
}
