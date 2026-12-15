/**
 * The settings string: strategy settings copied from the site and pasted into the in-game addon
 * (docs/export-format.md#settings-string-site--addon, ADR-0010).
 *
 *   AUC1:<strategyId>:<key>=<value>,<key>=<value>,...
 *
 * Only values that differ from the defaults are written, in the strategy's parameter order.
 * Numbers are plain decimals (money in copper), booleans true/false, selects their option value.
 * The addon decodes it with the same rules (addon/Auctioniser/Recommend/Params.lua); both sides are
 * checked against fixtures/strategy-parity.lua.
 */
import type { ParamSpec, ParamValue, RecommendationStrategy } from './types';

export const SETTINGS_PREFIX = 'AUC';
export const SETTINGS_VERSION = 1;

function formatValue(v: ParamValue): string {
  if (typeof v === 'number') return String(v);
  if (typeof v === 'boolean') return v ? 'true' : 'false';
  return v;
}

export function encodeSettings(
  strategy: { id: string; params: ParamSpec },
  params: Readonly<Record<string, ParamValue>>,
): string {
  const parts: string[] = [];
  for (const [key, def] of Object.entries(strategy.params)) {
    const v = params[key];
    if (v === undefined || v === def.default) continue;
    parts.push(`${key}=${formatValue(v)}`);
  }
  return `${SETTINGS_PREFIX}${SETTINGS_VERSION}:${strategy.id}:${parts.join(',')}`;
}

export type DecodedSettings =
  | {
      ok: true;
      strategyId: string;
      /** Only the keys the string set, already validated and clamped. */
      params: Record<string, ParamValue>;
      /** One per value that was ignored, defaulted or clamped. */
      warnings: string[];
    }
  | { ok: false; error: string };

/** Matches the addon's Lua pattern ^AUC(%d+):([%w%-]+):(.*)$ */
const SHAPE = /^AUC(\d+):([A-Za-z0-9-]+):(.*)$/;
const NUMBER = /^-?\d+(\.\d+)?$/;

export function decodeSettings(text: string, strategies: readonly RecommendationStrategy[]): DecodedSettings {
  const m = SHAPE.exec(text.trim());
  if (!m) return { ok: false, error: 'Not an Auctioniser settings string.' };
  const version = Number(m[1]);
  if (version !== SETTINGS_VERSION)
    return { ok: false, error: `Settings string version ${version} isn't supported.` };
  const strategy = strategies.find((s) => s.id === m[2]);
  if (!strategy) return { ok: false, error: `Unknown strategy "${m[2]}".` };

  const params: Record<string, ParamValue> = {};
  const warnings: string[] = [];
  for (const part of m[3]!.split(',')) {
    const pair = part.trim();
    if (!pair) continue;
    const eq = pair.indexOf('=');
    const key = eq < 0 ? pair : pair.slice(0, eq).trim();
    const raw = eq < 0 ? '' : pair.slice(eq + 1).trim();
    const def = Object.hasOwn(strategy.params, key) ? strategy.params[key] : undefined;
    if (!def) {
      warnings.push(`Unknown setting "${key}" ignored.`);
      continue;
    }
    if (def.kind === 'number') {
      if (!NUMBER.test(raw)) {
        warnings.push(`${key}: "${raw}" isn't a number, default used.`);
        continue;
      }
      let n = Number(raw);
      if (def.min !== undefined && n < def.min) {
        warnings.push(`${key}: ${raw} raised to ${def.min}.`);
        n = def.min;
      }
      if (def.max !== undefined && n > def.max) {
        warnings.push(`${key}: ${raw} lowered to ${def.max}.`);
        n = def.max;
      }
      params[key] = n;
    } else if (def.kind === 'boolean') {
      if (raw === 'true' || raw === '1') params[key] = true;
      else if (raw === 'false' || raw === '0') params[key] = false;
      else warnings.push(`${key}: "${raw}" isn't true or false, default used.`);
    } else if (def.options.some((o) => o.value === raw)) {
      params[key] = raw;
    } else {
      warnings.push(`${key}: "${raw}" isn't one of the options, default used.`);
    }
  }
  return { ok: true, strategyId: strategy.id, params, warnings };
}
