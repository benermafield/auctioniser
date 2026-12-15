import type { UnixSeconds } from '../model/types';

export function formatDateTime(t: UnixSeconds): string {
  return new Date(t * 1000).toLocaleString('en-GB', { dateStyle: 'medium', timeStyle: 'short' });
}

/** "just now", "5 minutes ago", "3 days ago". */
export function formatAge(t: UnixSeconds, now: UnixSeconds): string {
  const d = Math.max(0, now - t);
  if (d < 60) return 'just now';
  const units: [number, string][] = [
    [86400, 'day'],
    [3600, 'hour'],
    [60, 'minute'],
  ];
  for (const [size, name] of units) {
    if (d >= size) {
      const n = Math.floor(d / size);
      return `${n} ${name}${n === 1 ? '' : 's'} ago`;
    }
  }
  return 'just now';
}

export function formatBytes(n: number): string {
  if (n < 1024) return `${n} B`;
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)} KB`;
  return `${(n / 1024 / 1024).toFixed(1)} MB`;
}

export function nowSeconds(): UnixSeconds {
  return Math.floor(Date.now() / 1000);
}
