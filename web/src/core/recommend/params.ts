/** Defaults and validation for strategy parameters, driven by the strategy's ParamSpec. */
import type { ParamSpec, ParamValue, ParamValues } from './types';

export function defaultParams<S extends ParamSpec>(spec: S): ParamValues<S> {
  const out: Record<string, ParamValue> = {};
  for (const [key, def] of Object.entries(spec)) out[key] = def.default;
  return out as ParamValues<S>;
}

/** Saved or typed-in values → valid params: wrong types and unknown options fall back to defaults; numbers are clamped. */
export function sanitiseParams<S extends ParamSpec>(
  spec: S,
  raw: Readonly<Record<string, unknown>> | undefined,
): ParamValues<S> {
  const out: Record<string, ParamValue> = {};
  for (const [key, def] of Object.entries(spec)) {
    const v = raw?.[key];
    if (def.kind === 'number') {
      let n = typeof v === 'number' && Number.isFinite(v) ? v : def.default;
      if (def.min !== undefined) n = Math.max(def.min, n);
      if (def.max !== undefined) n = Math.min(def.max, n);
      out[key] = n;
    } else if (def.kind === 'boolean') {
      out[key] = typeof v === 'boolean' ? v : def.default;
    } else {
      out[key] = typeof v === 'string' && def.options.some((o) => o.value === v) ? v : def.default;
    }
  }
  return out as ParamValues<S>;
}
