import type { Copper } from '../model/types';

/** 1234567 → "123g 45s 67c". Zero parts are omitted (except for 0 itself → "0c"). */
export function formatMoney(copper: Copper): string {
  const sign = copper < 0 ? '-' : '';
  let c = Math.round(Math.abs(copper));
  const g = Math.floor(c / 10000);
  c -= g * 10000;
  const s = Math.floor(c / 100);
  c -= s * 100;
  const parts: string[] = [];
  if (g) parts.push(`${g.toLocaleString('en-GB')}g`);
  if (s) parts.push(`${s}s`);
  if (c || parts.length === 0) parts.push(`${c}c`);
  return sign + parts.join(' ');
}
