/**
 * Raw export (latest schema version, already migrated) → Snapshot.
 * Validates as it goes: bad entries are skipped and reported as issues; only a
 * broken envelope is fatal.
 */
import type { LuaValue } from '../import/luaParser';
import { asRecord, isObj, Reader, type Issue, type Obj } from '../schema/read';
import type {
  Character,
  ItemInfo,
  ItemStack,
  LocationData,
  MarketData,
  MarketPrice,
  OwnedAuction,
  Snapshot,
  StackLocation,
} from './types';
import { STACK_LOCATIONS } from './types';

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
  const auctioneer = r.record(market, 'auctioneer', `${root}.market`) ?? {};
  for (const [serverKey, raw] of Object.entries(auctioneer)) {
    const path = `${root}.market.auctioneer["${serverKey}"]`;
    if (!isObj(raw)) {
      r.issue(path, 'expected a table');
      continue;
    }
    const m: MarketData = {
      source: 'auctioneer',
      serverKey,
      addonVersion: r.str(raw, 'addonVersion', path),
      auctioneerServerKey: r.str(raw, 'auctioneerServerKey', path),
      collectedAt: r.num(raw, 'collectedAt', path),
      lastScanAt: r.num(raw, 'lastScanAt', path),
      prices: {},
    };
    const prices = r.record(raw, 'prices', path) ?? {};
    for (const [itemKey, p] of Object.entries(prices)) {
      const pp = `${path}.prices["${itemKey}"]`;
      if (!isObj(p)) {
        r.issue(pp, 'expected a table');
        continue;
      }
      const price: MarketPrice = {
        marketValue: r.num(p, 'marketValue', pp),
        seenCount: r.num(p, 'seenCount', pp),
      };
      const current = r.record(p, 'current', pp);
      if (current) {
        price.current = {
          minBuyout: r.num(current, 'minBuyout', `${pp}.current`),
          numAuctions: r.num(current, 'numAuctions', `${pp}.current`),
          quantity: r.num(current, 'quantity', `${pp}.current`),
        };
      }
      const stats = r.record(p, 'stats', pp);
      if (stats) price.stats = stats;
      m.prices[itemKey] = price;
    }
    snapshot.markets.push(m);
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
