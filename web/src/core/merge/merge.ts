/**
 * Merge the Snapshots of every stored file into one Dataset (ADR-0006).
 *
 * Rules:
 *  - Characters are matched by key ("Name-Realm").
 *  - Character details, each stack location and the auctions list are chosen
 *    independently: the newest `updatedAt` wins.
 *  - Item info: the snapshot with the newest `exportedAt` wins.
 *  - Market data: per source + serverKey, newest `collectedAt` (else `exportedAt`) wins.
 *  - Ties go to the most recently imported file.
 *  - Everything chosen records the import it came from (provenance).
 */
import type {
  AuctionScan,
  Character,
  CharacterKey,
  ItemInfo,
  ItemKey,
  ItemStack,
  LocationData,
  MarketData,
  OwnedAuction,
  Snapshot,
  StackLocation,
  UnixSeconds,
} from '../model/types';
import { marketId, STACK_LOCATIONS } from '../model/types';

export interface MergeInput {
  importId: string;
  importedAt: UnixSeconds;
  snapshot: Snapshot;
}

export type Sourced<T> = T & { importId: string };

export interface DatasetCharacter extends Omit<Character, 'locations' | 'auctions'> {
  /** The import the character details (level, money, …) came from. */
  importId: string;
  locations: Partial<Record<StackLocation, Sourced<LocationData<ItemStack>>>>;
  auctions?: Sourced<LocationData<OwnedAuction>>;
}

export interface Dataset {
  /** Most recently updated first. */
  characters: DatasetCharacter[];
  items: Record<ItemKey, Sourced<ItemInfo>>;
  /** Keyed by marketId(): "<source>:<serverKey>". */
  markets: Record<string, Sourced<MarketData>>;
  /**
   * For each import: how many pieces of character or market data it supplies.
   * 0 means everything in it has been superseded by newer files.
   */
  contributions: Record<string, number>;
}

export function emptyDataset(): Dataset {
  return { characters: [], items: {}, markets: {}, contributions: {} };
}

export function mergeSnapshots(inputs: readonly MergeInput[]): Dataset {
  // Process oldest import first, so that on equal timestamps the later import wins (>=).
  const ordered = [...inputs].sort((a, b) => a.importedAt - b.importedAt);

  const characters = new Map<CharacterKey, DatasetCharacter>();
  const items: Record<ItemKey, Sourced<ItemInfo> & { _at: number }> = {};
  const markets: Record<string, Sourced<MarketData> & { _at: number }> = {};
  // Full scans are chosen apart from prices: newest scannedAt per auction house.
  const scans: Record<string, { listings: AuctionScan; importId: string }> = {};

  for (const { importId, snapshot } of ordered) {
    for (const c of snapshot.characters) {
      const existing = characters.get(c.key);
      const { locations, auctions, ...details } = c;
      const merged: DatasetCharacter =
        existing && existing.updatedAt > c.updatedAt
          ? existing
          : { ...details, importId, locations: existing?.locations ?? {}, auctions: existing?.auctions };

      for (const loc of STACK_LOCATIONS) {
        const incoming = locations[loc];
        const current = merged.locations[loc];
        if (incoming && (!current || incoming.updatedAt >= current.updatedAt)) {
          merged.locations[loc] = { ...incoming, importId };
        }
      }
      if (auctions && (!merged.auctions || auctions.updatedAt >= merged.auctions.updatedAt)) {
        merged.auctions = { ...auctions, importId };
      }
      characters.set(c.key, merged);
    }

    for (const info of Object.values(snapshot.items)) {
      const current = items[info.itemKey];
      if (!current || snapshot.exportedAt >= current._at) {
        items[info.itemKey] = { ...info, importId, _at: snapshot.exportedAt };
      }
    }

    for (const m of snapshot.markets) {
      const id = marketId(m);
      const at = m.collectedAt ?? snapshot.exportedAt;
      const current = markets[id];
      if (!current || at >= current._at) {
        markets[id] = { ...m, importId, _at: at };
      }
      const scan = scans[id];
      if (m.listings && (!scan || m.listings.scannedAt >= scan.listings.scannedAt)) {
        scans[id] = { listings: m.listings, importId };
      }
    }
  }

  const contributions: Record<string, number> = {};
  for (const { importId } of inputs) contributions[importId] = 0;
  const credit = (id: string) => (contributions[id] = (contributions[id] ?? 0) + 1);

  const charList = [...characters.values()].sort((a, b) => b.updatedAt - a.updatedAt);
  for (const c of charList) {
    credit(c.importId);
    for (const loc of Object.values(c.locations)) if (loc) credit(loc.importId);
    if (c.auctions) credit(c.auctions.importId);
  }

  const outMarkets: Record<string, Sourced<MarketData>> = {};
  for (const [id, { _at: _unused, ...m }] of Object.entries(markets)) {
    const scan = scans[id];
    if (scan) m.listings = scan.listings;
    else delete m.listings;
    outMarkets[id] = m;
    credit(m.importId);
    if (scan && scan.importId !== m.importId) credit(scan.importId);
  }

  const outItems: Record<ItemKey, Sourced<ItemInfo>> = {};
  for (const [k, { _at: _unused, ...info }] of Object.entries(items)) outItems[k] = info;

  return { characters: charList, items: outItems, markets: outMarkets, contributions };
}
