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
  });
});
