/**
 * Raw export (latest schema version, already migrated) → Snapshot.
 * Validates as it goes: bad entries are skipped and reported as issues; only a
 * broken envelope is fatal.
 */
import type { LuaValue } from '../import/luaParser';
import { asRecord, isObj, Reader, type Issue, type Obj } from '../schema/read';
import { dayClock, decodeHistory, decodeLadder, toDailyPrices, type RawDay } from './marketCodec';
import type {
  AuctionScan,
  Character,
  DailyPrice,
  ItemInfo,
  ItemListings,
  ItemStack,
  LocationData,
  MarketData,
  MarketPrice,
  MarketSource,
  OwnedAuction,
  Snapshot,
  StackLocation,
} from './types';
import { MARKET_SOURCES, STACK_LOCATIONS } from './types';

export interface NormaliseResult {
  snapshot: Snapshot;
  issues: Issue[];
}

export function normaliseV1(db: Obj): NormaliseResult {
  const r = new Reader();
  const root = 'AuctioniserDB';

  const snapshot: Snapshot = {
    schemaVersion: r.num(db, 'schemaVersion', root, true) ?? 1,
    addonVersion: r.str(db, 'addonVersion', root) ?? 'unknown',
    exportedAt: r.num(db, 'exportedAt', root, true) ?? 0,
    characters: [],
    items: {},
    markets: [],
  };

  const client = r.record(db, 'client', root);
  if (client) {
    snapshot.client = {
      interfaceVersion: r.num(client, 'interfaceVersion', `${root}.client`),
      build: r.str(client, 'build', `${root}.client`),
      locale: r.str(client, 'locale', `${root}.client`),
    };
  }

  const characters = r.record(db, 'characters', root) ?? {};
  for (const [key, raw] of Object.entries(characters)) {
    const c = readCharacter(r, key, raw, `${root}.characters["${key}"]`);
    if (c) snapshot.characters.push(c);
  }

  const items = r.record(db, 'items', root) ?? {};
  for (const [itemKey, raw] of Object.entries(items)) {
    const path = `${root}.items["${itemKey}"]`;
    if (!isObj(raw)) {
      r.issue(path, 'expected a table');
      continue;
    }
    const info: ItemInfo = {
      itemKey,
      name: r.str(raw, 'name', path) ?? `Item ${itemKey}`,
      link: r.str(raw, 'link', path),
      quality: r.num(raw, 'quality', path),
      itemLevel: r.num(raw, 'itemLevel', path),
      requiredLevel: r.num(raw, 'requiredLevel', path),
      classID: r.num(raw, 'classID', path),
      subclassID: r.num(raw, 'subclassID', path),
      maxStack: r.num(raw, 'maxStack', path),
      vendorPrice: r.num(raw, 'vendorPrice', path),
      bindType: r.num(raw, 'bindType', path),
      icon: r.num(raw, 'icon', path),
    };
    snapshot.items[itemKey] = info;
  }

  const market = r.record(db, 'market', root) ?? {};
  for (const [source, byServer] of Object.entries(market)) {
    if (!(MARKET_SOURCES as readonly string[]).includes(source)) {
      r.issue(`${root}.market.${source}`, `price source "${source}" isn't supported, ignored`);
      continue;
    }
    const servers = asRecord(byServer);
    if (!servers) {
      r.issue(`${root}.market.${source}`, 'expected a table');
      continue;
    }
    for (const [serverKey, raw] of Object.entries(servers)) {
      const path = `${root}.market.${source}["${serverKey}"]`;
      if (!isObj(raw)) {
        r.issue(path, 'expected a table');
        continue;
      }
      const m: MarketData = {
        source: source as MarketSource,
        serverKey,
        addonVersion: r.str(raw, 'addonVersion', path),
        collectedAt: r.num(raw, 'collectedAt', path),
        prices: {},
      };
      // Histories are decoded first: without Auctionator's day origin, dates are placed
      // relative to the newest day in this market.
      const histories: { target: { history?: DailyPrice[] }; days: RawDay[] }[] = [];
      const readHistory = (o: Obj, at: string, target: { history?: DailyPrice[] }) => {
        const text = r.str(o, 'history', at);
        if (text) histories.push({ target, days: decodeHistory(text) });
      };

      const prices = r.record(raw, 'prices', path) ?? {};
      for (const [itemKey, p] of Object.entries(prices)) {
        const pp = `${path}.prices["${itemKey}"]`;
        if (!isObj(p)) {
          r.issue(pp, 'expected a table');
          continue;
        }
        const price: MarketPrice = {
          minBuyout: r.num(p, 'minBuyout', pp),
          ageDays: r.num(p, 'ageDays', pp),
        };
        const exact = r.bool(p, 'exact', pp);
        if (exact !== undefined) price.exact = exact;
        readHistory(p, pp, price);
        m.prices[itemKey] = price;
      }

      const listings = r.record(raw, 'listings', path);
      if (listings) {
        const lp = `${path}.listings`;
        const scan: AuctionScan = {
          scannedAt: r.num(listings, 'scannedAt', lp, true) ?? 0,
          auctions: r.num(listings, 'auctions', lp),
          items: {},
        };
        for (const [itemKey, e] of Object.entries(r.record(listings, 'items', lp) ?? {})) {
          const ip = `${lp}.items["${itemKey}"]`;
          if (!isObj(e)) {
            r.issue(ip, 'expected a table');
            continue;
          }
          const levels = decodeLadder(r.str(e, 'ladder', ip) ?? '');
          const item: ItemListings = {
            levels,
            quantity: r.num(e, 'quantity', ip) ?? levels.reduce((n, l) => n + l.quantity, 0),
            auctions: r.num(e, 'auctions', ip) ?? levels.reduce((n, l) => n + l.auctions, 0),
          };
          const levelCount = r.num(e, 'levels', ip);
          if (levelCount !== undefined) item.levelCount = levelCount;
          const sellers = r.num(e, 'sellers', ip);
          if (sellers !== undefined) item.sellers = sellers;
          const own = r.num(e, 'own', ip);
          if (own !== undefined) item.own = own;
          readHistory(e, ip, item);
          scan.items[itemKey] = item;
        }
        m.listings = scan;
      }

      const newestDay = Math.max(0, ...histories.flatMap((h) => h.days.map((d) => d.day)));
      const clock = dayClock(
        r.num(raw, 'scanDay0', path),
        newestDay,
        m.collectedAt ?? m.listings?.scannedAt ?? snapshot.exportedAt,
      );
      for (const h of histories) if (h.days.length) h.target.history = toDailyPrices(h.days, clock);
      snapshot.markets.push(m);
    }
  }

  return { snapshot, issues: r.issues };
}

function readCharacter(r: Reader, key: string, raw: LuaValue, path: string): Character | undefined {
  if (!isObj(raw)) {
    r.issue(path, 'expected a table');
    return undefined;
  }
  const dash = key.lastIndexOf('-');
  const c: Character = {
    key,
    name: r.str(raw, 'name', path) ?? (dash > 0 ? key.slice(0, dash) : key),
    realm: r.str(raw, 'realm', path) ?? (dash > 0 ? key.slice(dash + 1) : ''),
    faction: r.str(raw, 'faction', path),
    class: r.str(raw, 'class', path),
    level: r.num(raw, 'level', path),
    money: r.num(raw, 'money', path),
    updatedAt: r.num(raw, 'updatedAt', path, true) ?? 0,
    locations: {},
  };

  const locations = r.record(raw, 'locations', path) ?? {};
  for (const loc of STACK_LOCATIONS) {
    const data = readLocation(r, locations[loc], `${path}.locations.${loc}`, readStack);
    if (data) c.locations[loc as StackLocation] = data;
  }
  for (const other of Object.keys(locations)) {
    if (!(STACK_LOCATIONS as readonly string[]).includes(other)) {
      r.issue(`${path}.locations.${other}`, 'unknown location, ignored');
    }
  }

  const auctions = readLocation(r, raw['auctions'], `${path}.auctions`, readAuction);
  if (auctions) c.auctions = auctions;
  return c;
}

function readLocation<T>(
  r: Reader,
  raw: LuaValue | undefined,
  path: string,
  readEntry: (r: Reader, o: Obj, path: string) => T | undefined,
): LocationData<T> | undefined {
  if (raw === undefined) return undefined;
  const o = asRecord(raw);
  if (!o) {
    r.issue(path, 'expected a table');
    return undefined;
  }
  const items: T[] = [];
  const list = r.array(o, 'items', path) ?? [];
  list.forEach((entry, i) => {
    const ep = `${path}.items[${i + 1}]`;
    if (!isObj(entry)) {
      r.issue(ep, 'expected a table');
      return;
    }
    const v = readEntry(r, entry, ep);
    if (v) items.push(v);
  });
  return { updatedAt: r.num(o, 'updatedAt', path, true) ?? 0, items };
}

function readStack(r: Reader, o: Obj, path: string): ItemStack | undefined {
  const itemKey = r.str(o, 'itemKey', path, true);
  const count = r.num(o, 'count', path, true);
  if (itemKey === undefined || count === undefined) return undefined;
  return { itemKey, count, bound: r.bool(o, 'bound', path) ?? false };
}

function readAuction(r: Reader, o: Obj, path: string): OwnedAuction | undefined {
  const itemKey = r.str(o, 'itemKey', path, true);
  const count = r.num(o, 'count', path, true);
  if (itemKey === undefined || count === undefined) return undefined;
  return {
    itemKey,
    count,
    bid: r.num(o, 'bid', path),
    buyout: r.num(o, 'buyout', path),
    timeLeft: r.num(o, 'timeLeft', path),
  };
}
