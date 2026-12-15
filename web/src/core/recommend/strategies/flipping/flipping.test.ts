import { describe, expect, it } from 'vitest';
import { defaultParams } from '../../params';
import { history, ladder, listing, makeInput, NOW } from '../../testing/makeInput';
import { flipping, flippingParams } from '.';

const STEADY = history(Array(10).fill(10000), [40, 30, 45, 35, 40, 30, 45, 35, 40, 30]);
const params = (over: Partial<ReturnType<typeof defaultParams<typeof flippingParams>>> = {}) => ({
  ...defaultParams(flippingParams),
  ...over,
});
const GOLD = 100_000_00; // 10,000g: budget is no constraint

describe('flipping', () => {
  it('snipes a cheap listing and relists just under the next one', () => {
    const input = makeInput({
      money: GOLD,
      items: { '1': listing(ladder([6000, 2], [9800, 10], [10000, 30]), { history: STEADY }) },
    });
    const {
      recommendations: [r],
    } = flipping.recommend(input, params({ minProfit: 5000 }));
    expect(r!.action).toBe('buy');
    expect(r!.buy).toMatchObject({ quantity: 2, maxUnitPrice: 6000, cost: 12000 });
    expect(r!.sell).toMatchObject({ to: 'auction', unitPrice: 9799, duration: '8h' });
    // 2 × 9799 = 19598; cut 980; lost deposits 2 × 20 (20% of the 1s vendor price); cost 12000
    expect(r!.expected).toEqual({ revenue: 19598, ahCut: 980, deposit: 40, cost: 12000, profit: 6578 });
    expect(r!.withinBudget).toBe(true);
    expect(r!.reasons[0]!.message).toContain('Buy 2 at up to 60s each');
  });

  it('resets a market when buying several levels pays more', () => {
    const input = makeInput({
      money: GOLD,
      items: { '1': listing(ladder([6000, 5], [7000, 5], [8000, 5], [12000, 20]), { history: STEADY }) },
    });
    const [r] = flipping.recommend(input, params()).recommendations;
    expect(r!.buy!.quantity).toBe(15);
    expect(r!.buy!.maxUnitPrice).toBe(8000);
    // Relists at the market value (the cap), under the 1.2g listings left.
    expect(r!.sell!.unitPrice).toBe(10000);
    expect(r!.expected!.profit).toBe(150000 - 7500 - 300 - 105000);
    expect(r!.reserve).toBe(52500);
  });

  it('respects the relist cap', () => {
    const input = makeInput({
      money: GOLD,
      items: { '1': listing(ladder([6000, 5], [12000, 20]), { history: STEADY }) },
    });
    const [r] = flipping.recommend(input, params({ relistAtPercent: 90, minProfit: 0 })).recommendations;
    expect(r!.sell!.unitPrice).toBe(9000);
  });

  it('uses the neutral auction house cut', () => {
    const items = { '1': listing(ladder([6000, 2], [9800, 10]), { history: STEADY }) };
    const faction = flipping.recommend(makeInput({ money: GOLD, items }), params({ minProfit: 0 }))
      .recommendations[0]!;
    const neutral = flipping.recommend(
      makeInput({ money: GOLD, items, serverKey: 'Stonemere-Neutral' }),
      params({ minProfit: 0 }),
    ).recommendations[0]!;
    expect(neutral.expected!.ahCut).toBe(Math.round(19598 * 0.15));
    expect(neutral.expected!.profit).toBeLessThan(faction.expected!.profit);
  });

  it('picks a smaller flip when the big one costs more than allowed per item', () => {
    const items = { '1': listing(ladder([6000, 5], [9000, 5], [9500, 5], [12000, 20]), { history: STEADY }) };
    // With plenty of gold, the full reset pays most.
    const [rich] = flipping.recommend(makeInput({ money: GOLD, items }), params()).recommendations;
    expect(rich!.buy!.quantity).toBe(15);
    // 25% of 2g = 50s per item: too little for anything here.
    const poor = flipping.recommend(makeInput({ money: 20000, items }), params());
    expect(poor.recommendations).toHaveLength(0);
    expect(poor.notes.at(-1)!.message).toContain('too expensive for your gold');
    // 25% of 20g = 5g: only buying the first 5 (3g + 1.5g headroom) fits.
    const [r] = flipping.recommend(makeInput({ money: 200000, items }), params()).recommendations;
    expect(r!.buy!.quantity).toBe(5);
    expect(r!.sell!.unitPrice).toBe(8999);
  });

  it('plans within the budget, best first', () => {
    const items = {
      big: listing(ladder([5000, 20], [10000, 20]), { history: STEADY }),
      small: listing(ladder([8000, 3], [10000, 20]), { history: STEADY }),
    };
    // Spendable 80g×80% = 64g... use 15g: big needs 10g + 5g headroom = 15g; small 2.4g + 1.2g.
    const result = flipping.recommend(
      makeInput({ money: 187500, items }),
      params({ maxItemPercent: 100, minProfit: 0 }),
    );
    const byKey = Object.fromEntries(result.recommendations.map((r) => [r.itemKey, r]));
    expect(byKey.big!.withinBudget).toBe(true);
    expect(byKey.small!.withinBudget).toBe(false);
    expect(byKey.small!.reasons.some((x) => x.code === 'over-budget')).toBe(true);
    expect(result.budget).toEqual({ gold: 187500, spendable: 150000, planned: 150000 });
  });

  it('refuses old scans', () => {
    const input = makeInput({
      money: GOLD,
      scannedAt: NOW - 30 * 3600,
      items: { '1': listing(ladder([6000, 5], [12000, 20]), { history: STEADY }) },
    });
    const result = flipping.recommend(input, params());
    expect(result.recommendations).toHaveLength(0);
    expect(result.notes[0]!.code).toBe('stale-scan');
  });

  it('guesses the market value from listings when history is thin, with a warning', () => {
    const input = makeInput({
      money: GOLD,
      items: { '1': listing(ladder([3000, 2], [10000, 10], [10500, 20]), { history: history([10000]) }) },
    });
    const [r] = flipping.recommend(input, params({ minProfit: 0 })).recommendations;
    expect(r!.reasons.some((x) => x.code === 'little-history')).toBe(true);
    expect(r!.confidence).toBeLessThan(0.5);
    expect(r!.sell!.unitPrice).toBe(9999);
  });

  it('skips volatile items', () => {
    const wild = history([10000, 4000, 15000, 7000, 12000, 5000, 9000]);
    const input = makeInput({
      money: GOLD,
      items: { '1': listing(ladder([3000, 5], [20000, 5]), { history: wild }) },
    });
    const result = flipping.recommend(input, params());
    expect(result.recommendations).toHaveLength(0);
    expect(result.notes.at(-1)!.message).toContain('too volatile');
  });

  it('skips items that would take too long to sell', () => {
    const slow = history(Array(10).fill(10000), [10, 11, 10, 11, 10, 11, 10, 11, 10, 11]);
    const input = makeInput({
      money: GOLD,
      items: { '1': listing(ladder([5000, 40], [12000, 5]), { history: slow }) },
    });
    // Turnover 1/day → ~0.5 sales a day: 40 units is ~80 days.
    expect(flipping.recommend(input, params()).recommendations).toHaveLength(0);
  });

  it('counts what you already hold towards time to sell', () => {
    const items = { '1': listing(ladder([6000, 4], [12000, 5]), { history: STEADY }) };
    const free = flipping.recommend(makeInput({ money: GOLD, items }), params({ minProfit: 0 }))
      .recommendations[0]!;
    const held = flipping.recommend(
      makeInput({
        money: GOLD,
        items,
        holdings: { '1': [{ character: 'Thandrel-Stonemere', location: 'bags', count: 20, updatedAt: NOW }] },
      }),
      params({ minProfit: 0 }),
    ).recommendations[0]!;
    expect(held.reasons.some((x) => x.code === 'already-held')).toBe(true);
    expect(held.details!.find((d) => d.label === 'Days to sell')!.value).toBeGreaterThan(
      free.details!.find((d) => d.label === 'Days to sell')!.value,
    );
  });

  it('explains when there is no scan', () => {
    const input = makeInput({ money: GOLD, items: {} });
    input.market = { ...input.market, listings: undefined };
    expect(flipping.recommend(input, params()).notes[0]!.code).toBe('no-scan');
  });
});
