/**
 * Robust statistics over market data, shared by strategies. Pure functions.
 *
 * Auctionator's history holds the *lowest* price seen each day, so a single silly listing can
 * set a day's value. Everything here is therefore median-based and drops outlier days.
 */
import type { Copper, DailyPrice, PriceLevel, UnixSeconds } from '../model/types';

const DAY = 86400;
/** Scales a median absolute deviation to be comparable with a standard deviation. */
const MAD_SCALE = 1.4826;

export function median(values: readonly number[]): number | undefined {
  if (values.length === 0) return undefined;
  const s = [...values].sort((a, b) => a - b);
  const mid = s.length >> 1;
  return s.length % 2 ? s[mid]! : (s[mid - 1]! + s[mid]!) / 2;
}

/** The value at which half the total weight is below (lower median on ties). */
export function weightedMedian(points: readonly { value: number; weight: number }[]): number | undefined {
  const s = points.filter((p) => p.weight > 0).sort((a, b) => a.value - b.value);
  const total = s.reduce((n, p) => n + p.weight, 0);
  if (total === 0) return undefined;
  let acc = 0;
  for (const p of s) {
    acc += p.weight;
    if (acc >= total / 2) return p.value;
  }
  return s[s.length - 1]!.value;
}

export function mad(values: readonly number[]): number | undefined {
  const m = median(values);
  if (m === undefined) return undefined;
  return median(values.map((v) => Math.abs(v - m)));
}

export interface HistoryStats {
  /** Recency-weighted median of the daily lows, outlier days removed. */
  marketValue: Copper;
  /** Days with data inside the lookback window (after removing outliers). */
  days: number;
  /** Outlier days dropped. */
  outliers: number;
  /** Typical relative day-to-day spread: scaled MAD / market value (0.1 = ±10%). */
  volatility: number;
  /** Median number listed per day, when the source records it. */
  typicalAvailable?: number;
  /**
   * Mean absolute change in the number listed from one recorded day to the next. An upper bound
   * on daily sales: listings also appear, expire and get cancelled.
   */
  turnover?: number;
}

export interface HistoryOptions {
  lookbackDays: number;
  /** Days this recent count double (like TSM's market value favouring the last 3 days). */
  recentDays?: number;
}

export function historyStats(
  history: readonly DailyPrice[] | undefined,
  now: UnixSeconds,
  { lookbackDays, recentDays = 3 }: HistoryOptions,
): HistoryStats | undefined {
  if (!history?.length) return undefined;
  const since = now - lookbackDays * DAY;
  const window = history.filter((d) => d.day > since && d.minBuyout > 0);
  if (window.length === 0) return undefined;

  // Hampel filter: drop days more than 3 scaled MADs from the median. The spread has a floor
  // of 10% of the median, so a very steady price doesn't turn small moves into outliers.
  const lows = window.map((d) => d.minBuyout);
  const m = median(lows)!;
  const spread = Math.max(MAD_SCALE * (mad(lows) ?? 0), 0.1 * m);
  const kept = window.filter((d) => Math.abs(d.minBuyout - m) <= 3 * spread);

  const recentSince = now - recentDays * DAY;
  const marketValue = weightedMedian(
    kept.map((d) => ({ value: d.minBuyout, weight: d.day >= recentSince ? 2 : 1 })),
  )!;
  const keptLows = kept.map((d) => d.minBuyout);
  const volatility = marketValue > 0 ? (MAD_SCALE * (mad(keptLows) ?? 0)) / marketValue : 0;

  const withAvail = [...window].filter((d) => d.available !== undefined).sort((a, b) => a.day - b.day);
  const stats: HistoryStats = {
    marketValue: Math.round(marketValue),
    days: kept.length,
    outliers: window.length - kept.length,
    volatility,
  };
  if (withAvail.length) stats.typicalAvailable = median(withAvail.map((d) => d.available!));
  if (withAvail.length >= 2) {
    let sum = 0;
    for (let i = 1; i < withAvail.length; i++)
      sum += Math.abs(withAvail[i]!.available! - withAvail[i - 1]!.available!);
    stats.turnover = sum / (withAvail.length - 1);
  }
  return stats;
}

/** Quantity-weighted median unit price of current listings: a rough stand-in for market value. */
export function ladderMedian(levels: readonly PriceLevel[]): Copper | undefined {
  const v = weightedMedian(levels.map((l) => ({ value: l.unitPrice, weight: l.quantity })));
  return v === undefined ? undefined : Math.round(v);
}
