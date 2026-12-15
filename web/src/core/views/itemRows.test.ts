import { describe, expect, it } from 'vitest';
import { fixture } from '../../test/fixtures';
import { loadExport } from '../import/loadExport';
import { mergeSnapshots } from '../merge/merge';
import { buildItemRows } from './itemRows';

function dataset() {
  const inputs = ['export-v1-basic.lua', 'export-v1-second-account.lua'].map((name, i) => {
    const r = loadExport(fixture(name));
    if (!r.ok) throw new Error(r.message);
    return { importId: name, importedAt: i, snapshot: r.snapshot };
  });
  return mergeSnapshots(inputs);
}

describe('buildItemRows', () => {
  const d = dataset();

  it('totals one character across locations, with its auction house prices', () => {
    const rows = buildItemRows(d, 'Thandrel-Stonemere', 1765799000 + 2 * 86400);
    const linen = rows.find((r) => r.itemKey === '2589')!;
    expect(linen.total).toBe(27);
    expect(linen.byLocation).toEqual({ bags: 27, bank: 0, mail: 0, auctions: 0 });
    expect(linen.market?.minBuyout).toBe(180);
    expect(linen.priceAgeDays).toBe(2); // 0 days old when read, read 2 days ago

    const runecloth = rows.find((r) => r.itemKey === '14047')!;
    expect(runecloth.byLocation).toMatchObject({ bags: 15, bank: 20 });

    const gromsblood = rows.find((r) => r.itemKey === '8846')!;
    expect(gromsblood.byLocation).toMatchObject({ bank: 12, auctions: 5 });

    expect(rows.find((r) => r.itemKey === '6948')?.bound).toBe(true);
  });

  it('covers all characters, splitting counts per character', () => {
    const rows = buildItemRows(d, 'all', 1765799000);
    const runecloth = rows.find((r) => r.itemKey === '14047')!;
    expect(runecloth.total).toBe(55);
    expect(runecloth.byCharacter).toEqual({ 'Thandrel-Stonemere': 35, 'Mulebank-Stonemere': 20 });
    expect(runecloth.market?.minBuyout).toBe(1795); // both on the same AH
    expect(rows.find((r) => r.itemKey === '4338')?.market?.minBuyout).toBe(1100);
  });
});
