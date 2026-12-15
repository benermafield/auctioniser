import { describe, expect, it } from 'vitest';
import type { DailyPrice } from '../model/types';
import { historyStats, ladderMedian, mad, median, weightedMedian } from './stats';

const DAY = 86400;
const NOW = 1_765_800_000;
const days = (lows: number[], available?: number[]): DailyPrice[] =>
  lows.map((minBuyout, i) => ({ day: NOW - i * DAY, minBuyout, available: available?.[i] }));

describe('basic statistics', () => {
  it('median, weighted median and MAD', () => {
    expect(median([3, 1, 2])).toBe(2);
    expect(median([4, 1, 2, 3])).toBe(2.5);
    expect(median([])).toBeUndefined();
    expect(
      weightedMedian([
        { value: 1, weight: 1 },
        { value: 10, weight: 3 },
      ]),
    ).toBe(10);
    expect(mad([1, 2, 3, 4, 100])).toBe(1);
  });
});

describe('historyStats', () => {
  it('drops outlier days and favours recent ones', () => {
    // Newest first. One silly 5c listing two days ago.
    const s = historyStats(days([110, 100, 5, 100, 100, 100, 100]), NOW, { lookbackDays: 14 })!;
    expect(s.outliers).toBe(1);
    expect(s.days).toBe(6);
    expect(s.marketValue).toBe(100);
    expect(s.volatility).toBeCloseTo(0);
  });

  it('ignores days outside the lookback window', () => {
    const s = historyStats(days([100, 100, 900, 900, 900]), NOW, { lookbackDays: 2 })!;
    expect(s.days).toBe(2);
    expect(s.marketValue).toBe(100);
  });

  it('measures listing volume and turnover', () => {
    const s = historyStats(days([100, 100, 100, 100], [50, 70, 40, 40]), NOW, { lookbackDays: 14 })!;
    expect(s.typicalAvailable).toBe(45);
    expect(s.turnover).toBeCloseTo((0 + 30 + 20) / 3);
  });

  it('measures volatility as a share of the market value', () => {
    const s = historyStats(days([80, 100, 120, 100, 90, 110]), NOW, { lookbackDays: 14 })!;
    expect(s.volatility).toBeGreaterThan(0.1);
    expect(s.volatility).toBeLessThan(0.3);
  });

  it('returns undefined without data', () => {
    expect(historyStats(undefined, NOW, { lookbackDays: 14 })).toBeUndefined();
    expect(historyStats(days([100]), NOW + 30 * DAY, { lookbackDays: 14 })).toBeUndefined();
  });
});

describe('ladderMedian', () => {
  it('weights by quantity', () => {
    expect(
      ladderMedian([
        { unitPrice: 50, quantity: 1, auctions: 1 },
        { unitPrice: 100, quantity: 10, auctions: 2 },
        { unitPrice: 105, quantity: 20, auctions: 1 },
      ]),
    ).toBe(105);
  });
});
