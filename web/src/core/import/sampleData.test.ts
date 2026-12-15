import { describe, expect, it } from 'vitest';
import { fixture } from '../../test/fixtures';
import { loadExport } from './loadExport';
import { rebaseSampleTimes } from './sampleData';

describe('rebaseSampleTimes', () => {
  it('moves the newest timestamp to now, keeping gaps', () => {
    const now = 2_000_000_000;
    const r = loadExport(rebaseSampleTimes(fixture('export-v1-basic.lua'), now));
    if (!r.ok) throw new Error(r.message);
    const t = r.snapshot.characters.find((c) => c.name === 'Thandrel')!;
    expect(r.snapshot.exportedAt).toBe(now);
    expect(t.updatedAt).toBe(now);
    expect(t.locations.bank!.updatedAt).toBe(now - 100000); // was 100000s older than exportedAt
    const market = r.snapshot.markets[0]!;
    expect(market.listings!.scannedAt).toBe(now - 1300);
    // History dates move with the rest: the newest day is still the export's day.
    const newest = market.listings!.items['2589']!.history![0]!.day;
    expect(now - newest).toBeGreaterThanOrEqual(0);
    expect(now - newest).toBeLessThan(86400);
  });
});
