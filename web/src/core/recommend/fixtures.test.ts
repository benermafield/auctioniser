/** The whole pipeline, from the sample export file to recommendations. */
import { describe, expect, it } from 'vitest';
import { fixture } from '../../test/fixtures';
import { loadExport } from '../import/loadExport';
import { mergeSnapshots } from '../merge/merge';
import { auctionHousesFor, buildStrategyInput } from './input';
import { runStrategy, strategies, strategyById } from './registry';

function dataset() {
  const r = loadExport(fixture('export-v1-basic.lua'));
  if (!r.ok) throw new Error(r.message);
  return mergeSnapshots([{ importId: 'A', importedAt: 1, snapshot: r.snapshot }]);
}
// Ten minutes after the fixture's scan.
const NOW = 1765798700 + 600;

describe('strategies on the sample export', () => {
  const d = dataset();

  it('offers the character its own auction house', () => {
    expect(auctionHousesFor(d, 'Thandrel-Stonemere')).toEqual(['Stonemere-Alliance']);
  });

  it('flipping: finds flips, explains the rest, and plans within the gold', () => {
    const input = buildStrategyInput(d, 'Thandrel-Stonemere', NOW)!;
    const result = runStrategy(strategyById('flipping'), input, {});
    const keys = result.recommendations.map((r) => r.itemKey);
    expect(keys.sort()).toEqual(['12363', '13468', '8846']);
    for (const r of result.recommendations) {
      expect(r.reasons.length).toBeGreaterThan(0);
      expect(r.expected!.profit).toBeGreaterThan(0);
      expect(r.sell!.unitPrice).toBeGreaterThan(r.buy!.maxUnitPrice);
    }
    // Arcane Crystal's vendor price isn't known: flagged.
    const arcane = result.recommendations.find((r) => r.itemKey === '12363')!;
    expect(arcane.reasons.some((x) => x.code === 'no-vendor-price')).toBe(true);
    // Gromsblood: 12 other sellers.
    const grom = result.recommendations.find((r) => r.itemKey === '8846')!;
    expect(grom.reasons.some((x) => x.code === 'crowded')).toBe(true);
    expect(result.budget!.gold).toBe(1234567);
    expect(result.budget!.planned).toBeLessThanOrEqual(result.budget!.spendable!);
    expect(result.notes.at(-1)!.message).toMatch(/Checked 6 items.*3 worth flipping/);
  });

  it('vendor flip: buys the Heavy Leather listed under its vendor price', () => {
    const input = buildStrategyInput(d, 'Thandrel-Stonemere', NOW)!;
    const [r, ...rest] = runStrategy(strategyById('vendor-flip'), input, {}).recommendations;
    expect(rest).toHaveLength(0);
    expect(r).toMatchObject({
      itemKey: '4234',
      buy: { quantity: 15, maxUnitPrice: 40 },
      sell: { to: 'vendor', unitPrice: 60 },
    });
    expect(r!.expected!.profit).toBe(300);
  });

  it('every strategy runs on the sample and explains itself', () => {
    const input = buildStrategyInput(d, 'Thandrel-Stonemere', NOW)!;
    for (const s of strategies) {
      const result = runStrategy(s, input, undefined);
      expect(result.notes.length).toBeGreaterThan(0);
      for (const r of result.recommendations) expect(r.reasons.length).toBeGreaterThan(0);
    }
  });
});
