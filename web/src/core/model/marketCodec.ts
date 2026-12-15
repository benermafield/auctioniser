/**
 * Decoders for the compact strings the addon writes for scans and history
 * (docs/export-format.md#full-scan-listings). Malformed parts are skipped.
 */
import type { DailyPrice, PriceLevel, UnixSeconds } from './types';

const DAY = 86400;

/** "unitPrice:quantity:auctions,..." → levels, cheapest first. */
export function decodeLadder(text: string): PriceLevel[] {
  const levels: PriceLevel[] = [];
  for (const part of text.split(',')) {
    const [p, q, a] = part.split(':').map(Number);
    if (!Number.isFinite(p) || !Number.isFinite(q) || p! <= 0 || q! <= 0) continue;
    levels.push({ unitPrice: p!, quantity: q!, auctions: Number.isFinite(a) && a! > 0 ? a! : 1 });
  }
  return levels.sort((x, y) => x.unitPrice - y.unitPrice);
}

export interface RawDay {
  day: number;
  minBuyout: number;
  available?: number;
}

/** "day:lowest[:available],..." → raw days (Auctionator day numbers), newest first. */
export function decodeHistory(text: string): RawDay[] {
  const days: RawDay[] = [];
  for (const part of text.split(',')) {
    const [d, low, avail] = part.split(':').map(Number);
    if (!Number.isFinite(d) || !Number.isFinite(low) || low! <= 0) continue;
    const entry: RawDay = { day: d!, minBuyout: low! };
    if (Number.isFinite(avail) && avail! >= 0) entry.available = avail!;
    days.push(entry);
  }
  return days.sort((a, b) => b.day - a.day);
}

/**
 * How to turn Auctionator day numbers into dates. With its day origin (scanDay0) that's exact.
 * Without it, assume the newest day number seen anywhere in the file is the day of `reference`.
 */
export function dayClock(scanDay0: number | undefined, newestDay: number, reference: UnixSeconds) {
  return (day: number): UnixSeconds =>
    scanDay0 !== undefined
      ? scanDay0 + day * DAY
      : Math.floor(reference / DAY) * DAY - (newestDay - day) * DAY;
}

export function toDailyPrices(days: RawDay[], clock: (day: number) => UnixSeconds): DailyPrice[] {
  return days.map((d) => {
    const out: DailyPrice = { day: clock(d.day), minBuyout: d.minBuyout };
    if (d.available !== undefined) out.available = d.available;
    return out;
  });
}
