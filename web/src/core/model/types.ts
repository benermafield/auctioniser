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

/** Prices come from Auctionator (ADR-0007). */
export const MARKET_SOURCES = ['auctionator'] as const;
export type MarketSource = (typeof MARKET_SOURCES)[number];

/** One day of a price history: the lowest buyout the source saw that day. */
export interface DailyPrice {
  /** Start of that day (approximate when the source's day origin is unknown). */
  day: UnixSeconds;
  minBuyout: Copper;
  /** How many were listed that day, if the source recorded it. */
  available?: number;
}

export interface MarketPrice {
  /** Lowest buyout per unit the last time the source saw this item on the AH. */
  minBuyout?: Copper;
  /** How old that price was, in days, when the addon read it (0 = seen that day). */
  ageDays?: number;
  /** false when the source only had a price for another variant (e.g. the base item, not "of the Owl"). */
  exact?: boolean;
  /** Daily lowest prices, newest first. */
  history?: DailyPrice[];
}

/** Buyable listings at one unit price. */
export interface PriceLevel {
  unitPrice: Copper;
  quantity: number;
  auctions: number;
}

/** What one item's listings looked like in a full AH scan (the player's own auctions excluded). */
export interface ItemListings {
  /** Cheapest first. May be capped: see levelCount. */
  levels: PriceLevel[];
  /** Buyable units and auctions across all levels (bid-only and own auctions excluded). */
  quantity: number;
  auctions: number;
  /** Total number of price levels, when more existed than `levels` holds. */
  levelCount?: number;
  /** Distinct other sellers. */
  sellers?: number;
  /** Units the player's own characters had listed. */
  own?: number;
  /** Daily lowest prices, newest first (read when the scan was recorded). */
  history?: DailyPrice[];
}

/** A full scan of one auction house: every listing, summarised per item. */
export interface AuctionScan {
  scannedAt: UnixSeconds;
  /** Auctions seen in the scan. */
  auctions?: number;
  items: Record<ItemKey, ItemListings>;
}

export interface MarketData {
  source: MarketSource;
  /** "<realm>-<faction>", or "<realm>-Neutral" for the goblin towns' auction house. */
  serverKey: ServerKey;
  /** The price addon's version. */
  addonVersion?: string;
  /** When the addon read these prices from the source. */
  collectedAt?: UnixSeconds;
  prices: Record<ItemKey, MarketPrice>;
  /** The latest full scan of this auction house, if one was recorded. */
  listings?: AuctionScan;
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

/** The auction house a character uses. The addon keys price data the same way. */
export function serverKeyFor(c: Pick<Character, 'realm' | 'faction'>): ServerKey {
  return c.faction ? `${c.realm}-${c.faction}` : c.realm;
}

/** The neutral (goblin towns) auction house on a character's realm. */
export function neutralServerKey(c: Pick<Character, 'realm'>): ServerKey {
  return `${c.realm}-Neutral`;
}

export function isNeutralServerKey(serverKey: ServerKey): boolean {
  return serverKey.endsWith('-Neutral');
}

export function marketId(m: Pick<MarketData, 'source' | 'serverKey'>): string {
  return `${m.source}:${m.serverKey}`;
}
