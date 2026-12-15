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
    expect(s.markets[0]?.prices['14047']).toEqual({ minBuyout: 1795, ageDays: 1 });
    expect(s.markets[0]?.prices['15215:1027']?.exact).toBe(false);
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
    expect(market.prices['2589']).toEqual({ minBuyout: 180, ageDays: 0 });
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
