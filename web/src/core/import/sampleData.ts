/**
 * The "try it with sample data" button imports the hand-written fixtures. Their
 * timestamps are fixed, so shift them to end at `now`: the demo then shows recent
 * data instead of year-old prices. Relative gaps between timestamps are kept.
 */
const TIME_FIELD = /(\["(?:updatedAt|exportedAt|collectedAt)"\]\s*=\s*)(\d+)/g;

export function rebaseSampleTimes(text: string, now: number): string {
  let latest = 0;
  for (const m of text.matchAll(TIME_FIELD)) latest = Math.max(latest, Number(m[2]));
  if (latest === 0) return text;
  const shift = now - latest;
  return text.replace(TIME_FIELD, (_, prefix: string, t: string) => `${prefix}${Number(t) + shift}`);
}
