import { describe, expect, it } from 'vitest';
import { fixture } from '../../test/fixtures';
import { loadExport } from './loadExport';

describe('loadExport', () => {
  it('loads the basic fixture without issues', () => {
    const r = loadExport(fixture('export-v1-basic.lua'));
    if (!r.ok) throw new Error(r.message);
    expect(r.issues).toEqual([]);
    const s = r.snapshot;
    expect(s.schemaVersion).toBe(1);
    expect(s.characters.map((c) => c.key).sort()).toEqual(['Mulebank-Stonemere', 'Thandrel-Stonemere']);

    const thandrel = s.characters.find((c) => c.name === 'Thandrel')!;
    expect(thandrel.locations.bags?.items).toHaveLength(5);
    expect(thandrel.locations.bank?.updatedAt).toBe(1765700000);
    expect(thandrel.locations.mail).toBeUndefined();
    expect(thandrel.auctions?.items[0]).toMatchObject({ itemKey: '8846', count: 5, buyout: 6000 });

    const mule = s.characters.find((c) => c.name === 'Mulebank')!;
    expect(mule.locations.bags?.items).toEqual([]); // empty Lua table → empty list

    expect(s.items['15215:1027']?.name).toBe('Mighty Rod of the Owl');
    expect(s.items['6948']?.vendorPrice).toBeUndefined();
    expect(s.markets).toHaveLength(1);
    expect(s.markets[0]?.serverKey).toBe('Stonemere-Alliance');
    expect(s.markets[0]?.source).toBe('auctionator');
    const market = s.markets[0]!;
    expect(market.prices['8846']).toEqual({ minBuyout: 1520, ageDays: 6 });
    expect(market.prices['15215:1027']?.exact).toBe(false);
    // History: Auctionator day numbers become dates through scanDay0 (1420070400 + day × 86400).
    expect(market.prices['14047']?.history?.[0]).toEqual({
      day: 1420070400 + 4000 * 86400,
      minBuyout: 1795,
      available: 420,
    });
    // The full scan: price ladders, cheapest first.
    const scan = market.listings!;
    expect(scan.scannedAt).toBe(1765798700);
    expect(Object.keys(scan.items)).toHaveLength(6);
    expect(scan.items['13468']!.levels[0]).toEqual({ unitPrice: 62000, quantity: 1, auctions: 1 });
    expect(scan.items['13468']!.history).toHaveLength(8);
    expect(scan.items['2589']).toMatchObject({ quantity: 800, auctions: 35, sellers: 18 });
    expect(s.items['12363']?.name).toBe('Arcane Crystal');
  });

  it('loads the second-account fixture', () => {
    const r = loadExport(fixture('export-v1-second-account.lua'));
    expect(r.ok).toBe(true);
  });

  it('loads the file produced by the addon in the simulated client (addon/tests)', () => {
    const r = loadExport(fixture('export-v1-addon-sim.lua'));
    if (!r.ok) throw new Error(r.message);
    expect(r.issues).toEqual([]);
    const s = r.snapshot;
    expect(s.client?.interfaceVersion).toBe(16001);
    expect(s.characters.map((c) => c.key).sort()).toEqual(['Mulebank-Stonemere', 'Thandrel-Stonemere']);
    const thandrel = s.characters.find((c) => c.name === 'Thandrel')!;
    expect(Object.keys(thandrel.locations).sort()).toEqual(['bags', 'bank', 'mail']);
    expect(thandrel.auctions?.items).toHaveLength(1);
    expect(s.items['15215:1027']?.link).toContain('item:15215');
    const market = s.markets[0]!;
    expect(market.serverKey).toBe('Stonemere-Alliance');
    expect(market.collectedAt).toBeGreaterThan(0);
    expect(market.prices['2589']).toMatchObject({ minBuyout: 180, ageDays: 0 });
    expect(market.prices['2589']?.history?.map((d) => d.minBuyout)).toEqual([180, 190, 210]);
    expect(market.listings?.items['2589']).toMatchObject({ quantity: 50, own: 40, sellers: 2 });
    expect(market.listings?.items['2589']?.levels).toEqual([
      { unitPrice: 180, quantity: 40, auctions: 2 },
      { unitPrice: 200, quantity: 10, auctions: 1 },
    ]);
    expect(market.prices['15215:1027']?.exact).toBe(false);
  });

  it('rejects files that are not Auctioniser exports', () => {
    expect(loadExport('SomeOtherAddonDB = { ["a"] = 1 }')).toMatchObject({
      ok: false,
      code: 'not-auctioniser',
    });
    expect(loadExport('this is not lua {')).toMatchObject({ ok: false, code: 'parse-error' });
    expect(loadExport('AuctioniserDB = { ["schemaVersion"] = "x" }')).toMatchObject({
      ok: false,
      code: 'invalid',
    });
  });

  it('ignores price sources it does not know (e.g. Auctioneer data from addon 0.1.0)', () => {
    const r = loadExport(`AuctioniserDB = { schemaVersion = 1, exportedAt = 1,
      market = { auctioneer = { ["R-Alliance"] = { prices = { ["1"] = { marketValue = 5 } } } } } }`);
    if (!r.ok) throw new Error(r.message);
    expect(r.snapshot.markets).toEqual([]);
    expect(r.issues[0]?.message).toContain('"auctioneer" isn\'t supported');
  });

  it('rejects files from a newer addon', () => {
    expect(loadExport('AuctioniserDB = { ["schemaVersion"] = 999 }')).toMatchObject({
      ok: false,
      code: 'too-new',
    });
  });

  it('skips bad entries but keeps the rest, reporting issues', () => {
    const r = loadExport(`AuctioniserDB = {
      schemaVersion = 1, exportedAt = 1,
      characters = { ["A-R"] = { updatedAt = 1, locations = { bags = { updatedAt = 1, items = {
        { itemKey = "1", count = 2 },
        { itemKey = "2" },
        "junk",
      } } } } },
    }`);
    if (!r.ok) throw new Error(r.message);
    expect(r.snapshot.characters[0]?.locations.bags?.items).toEqual([
      { itemKey: '1', count: 2, bound: false },
    ]);
    expect(r.issues.map((i) => i.path)).toEqual([
      'AuctioniserDB.characters["A-R"].locations.bags.items[2].count',
      'AuctioniserDB.characters["A-R"].locations.bags.items[3]',
    ]);
  });
});
