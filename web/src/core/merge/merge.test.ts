import { describe, expect, it } from 'vitest';
import { fixture } from '../../test/fixtures';
import { loadExport } from '../import/loadExport';
import type { Snapshot } from '../model/types';
import { mergeSnapshots } from './merge';

function snap(name: string): Snapshot {
  const r = loadExport(fixture(name));
  if (!r.ok) throw new Error(r.message);
  return r.snapshot;
}

describe('mergeSnapshots', () => {
  const basic = snap('export-v1-basic.lua');
  const second = snap('export-v1-second-account.lua');

  it('combines characters from several files, newest first', () => {
    const d = mergeSnapshots([
      { importId: 'A', importedAt: 10, snapshot: basic },
      { importId: 'B', importedAt: 20, snapshot: second },
    ]);
    expect(d.characters.map((c) => c.key)).toEqual([
      'Thandrel-Stonemere',
      'Mulebank-Stonemere',
      'Vexa-Ashfall',
    ]);
  });

  it('keeps the newest data per character regardless of upload order', () => {
    for (const order of [
      [basic, second],
      [second, basic],
    ]) {
      const d = mergeSnapshots(
        order.map((snapshot, i) => ({ importId: snapshot === basic ? 'A' : 'B', importedAt: i, snapshot })),
      );
      const t = d.characters.find((c) => c.key === 'Thandrel-Stonemere')!;
      expect(t.level).toBe(60);
      expect(t.importId).toBe('A');
      expect(t.locations.bags?.items).toHaveLength(5);
      expect(t.locations.bank?.importId).toBe('A');
      expect(d.items['2589']?.name).toBe('Linen Cloth');
    }
  });

  it('merges locations independently, keeping older data where nothing newer exists', () => {
    const newerBagsOnly: Snapshot = {
      ...basic,
      exportedAt: 1765900000,
      characters: [
        {
          ...basic.characters.find((c) => c.name === 'Thandrel')!,
          updatedAt: 1765900000,
          locations: { bags: { updatedAt: 1765900000, items: [] } },
          auctions: undefined,
        },
      ],
      markets: [],
    };
    const d = mergeSnapshots([
      { importId: 'A', importedAt: 1, snapshot: basic },
      { importId: 'C', importedAt: 2, snapshot: newerBagsOnly },
    ]);
    const t = d.characters.find((c) => c.name === 'Thandrel')!;
    expect(t.locations.bags?.importId).toBe('C');
    expect(t.locations.bank?.importId).toBe('A');
    expect(t.auctions?.importId).toBe('A');
  });

  it('keeps market data per auction house', () => {
    const d = mergeSnapshots([
      { importId: 'A', importedAt: 1, snapshot: basic },
      { importId: 'B', importedAt: 2, snapshot: second },
    ]);
    expect(Object.keys(d.markets).sort()).toEqual([
      'auctionator:Ashfall-Horde',
      'auctionator:Stonemere-Alliance',
    ]);
  });

  it('keeps the newest full scan even when another file has newer prices', () => {
    const market = basic.markets[0]!;
    // A later file with fresher prices but no scan, and one with an older scan.
    const pricesOnly: Snapshot = {
      ...basic,
      characters: [],
      markets: [{ ...market, collectedAt: market.collectedAt! + 3600, listings: undefined }],
    };
    const olderScan: Snapshot = {
      ...basic,
      characters: [],
      markets: [{ ...market, collectedAt: 1, listings: { scannedAt: 1, items: {} } }],
    };
    const d = mergeSnapshots([
      { importId: 'A', importedAt: 1, snapshot: basic },
      { importId: 'B', importedAt: 2, snapshot: pricesOnly },
      { importId: 'C', importedAt: 3, snapshot: olderScan },
    ]);
    const m = d.markets['auctionator:Stonemere-Alliance']!;
    expect(m.importId).toBe('B');
    expect(m.listings?.scannedAt).toBe(market.listings!.scannedAt);
    expect(d.contributions.A).toBeGreaterThan(0);
    expect(d.contributions.C).toBe(0);
  });

  it('reports which imports still contribute', () => {
    const d = mergeSnapshots([
      { importId: 'A', importedAt: 1, snapshot: basic },
      { importId: 'B', importedAt: 2, snapshot: second },
      { importId: 'A2', importedAt: 3, snapshot: basic }, // same data uploaded again: wins ties
    ]);
    expect(d.contributions['A']).toBe(0);
    expect(d.contributions['A2']).toBeGreaterThan(0);
    expect(d.contributions['B']).toBeGreaterThan(0); // Vexa and the Ashfall market
  });
});
