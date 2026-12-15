/**
 * The normalised domain model. Everything downstream of import uses these types,
 * never the raw export layout, so the file format can evolve behind migrations.
 */

/** "<itemID>" or "<itemID>:<suffixID>". See docs/export-format.md#item-identity. */
export type ItemKey = string;
/** "Name-Realm". */
export type CharacterKey = string;
/** Identifies one auction house's market data, e.g. "Stonemere-Alliance". */
export type ServerKey = string;
/** Money is always integer copper. */
export type Copper = number;
/** Seconds since the Unix epoch (what WoW's time() returns). */
export type UnixSeconds = number;

export const STACK_LOCATIONS = ['bags', 'bank', 'mail'] as const;
export type StackLocation = (typeof STACK_LOCATIONS)[number];
/** Every place an item can be: stack locations, plus the player's own auctions. */
export type LocationId = StackLocation | 'auctions';

export interface ItemInfo {
  itemKey: ItemKey;
  name: string;
  /** An item link the addon saw for this item (used for price lookups in game). */
  link?: string;
  /** 0 poor, 1 common, 2 uncommon, 3 rare, 4 epic, 5 legendary, … */
  quality?: number;
  itemLevel?: number;
  requiredLevel?: number;
  classID?: number;
  subclassID?: number;
  maxStack?: number;
  /** Per unit. Absent if the item can't be sold to a vendor. */
  vendorPrice?: Copper;
  bindType?: number;
  icon?: number;
}

export interface ItemStack {
  itemKey: ItemKey;
  count: number;
  bound: boolean;
}

export interface OwnedAuction {
  itemKey: ItemKey;
  count: number;
  bid?: Copper;
  buyout?: Copper;
  timeLeft?: number;
}

export interface LocationData<T> {
  updatedAt: UnixSeconds;
  items: T[];
}

export interface Character {
  key: CharacterKey;
  name: string;
  realm: string;
  faction?: string;
  class?: string;
  level?: number;
  money?: Copper;
  updatedAt: UnixSeconds;
  locations: Partial<Record<StackLocation, LocationData<ItemStack>>>;
  auctions?: LocationData<OwnedAuction>;
}

export interface MarketPrice {
  marketValue?: Copper;
  seenCount?: number;
  current?: { minBuyout?: Copper; numAuctions?: number; quantity?: number };
  /** Raw per-stat-module values from Auctioneer; shape not yet known. */
  stats?: Record<string, unknown>;
}

export interface MarketData {
  source: 'auctioneer';
  serverKey: ServerKey;
  addonVersion?: string;
  /** Auctioneer's own name for this auction house, for reference. */
  auctioneerServerKey?: string;
  /** When the addon read these prices from Auctioneer. */
  collectedAt?: UnixSeconds;
  /** When Auctioneer last scanned the AH, if it tells us. */
  lastScanAt?: UnixSeconds;
  prices: Record<ItemKey, MarketPrice>;
}

/** One export file, normalised. */
export interface Snapshot {
  schemaVersion: number;
  addonVersion: string;
  exportedAt: UnixSeconds;
  client?: { interfaceVersion?: number; build?: string; locale?: string };
  characters: Character[];
  items: Record<ItemKey, ItemInfo>;
  markets: MarketData[];
}

/** The market an AH character uses. Matches how the addon keys Auctioneer data (to be confirmed). */
export function serverKeyFor(c: Pick<Character, 'realm' | 'faction'>): ServerKey {
  return c.faction ? `${c.realm}-${c.faction}` : c.realm;
}

export function marketId(m: Pick<MarketData, 'source' | 'serverKey'>): string {
  return `${m.source}:${m.serverKey}`;
}
