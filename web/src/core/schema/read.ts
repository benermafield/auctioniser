/**
 * Small helpers for reading untrusted parsed data with type checks.
 * Problems are collected as Issues (with a path) instead of throwing, so one bad
 * entry doesn't sink a whole file.
 */
import type { LuaValue } from '../import/luaParser';

export interface Issue {
  path: string;
  message: string;
}

export type Obj = { [key: string]: LuaValue };

export function isObj(v: unknown): v is Obj {
  return typeof v === 'object' && v !== null && !Array.isArray(v);
}

/** A Lua table used as a list. `{}` (empty) is accepted as an empty list. */
export function asArray(v: unknown): LuaValue[] | undefined {
  if (Array.isArray(v)) return v;
  if (isObj(v) && Object.keys(v).length === 0) return [];
  return undefined;
}

/** A Lua table used as a map. An empty list is accepted as an empty map. */
export function asRecord(v: unknown): Obj | undefined {
  if (isObj(v)) return v;
  if (Array.isArray(v) && v.length === 0) return {};
  return undefined;
}

export class Reader {
  readonly issues: Issue[] = [];

  issue(path: string, message: string): void {
    this.issues.push({ path, message });
  }

  num(o: Obj, key: string, path: string, required: true): number | undefined;
  num(o: Obj, key: string, path: string, required?: false): number | undefined;
  num(o: Obj, key: string, path: string, required = false): number | undefined {
    const v = o[key];
    if (v === undefined) {
      if (required) this.issue(`${path}.${key}`, 'missing number');
      return undefined;
    }
    if (typeof v !== 'number' || !Number.isFinite(v)) {
      this.issue(`${path}.${key}`, `expected a number, got ${describe(v)}`);
      return undefined;
    }
    return v;
  }

  str(o: Obj, key: string, path: string, required = false): string | undefined {
    const v = o[key];
    if (v === undefined) {
      if (required) this.issue(`${path}.${key}`, 'missing text');
      return undefined;
    }
    if (typeof v === 'number') return String(v);
    if (typeof v !== 'string') {
      this.issue(`${path}.${key}`, `expected text, got ${describe(v)}`);
      return undefined;
    }
    return v;
  }

  bool(o: Obj, key: string, path: string): boolean | undefined {
    const v = o[key];
    if (v === undefined) return undefined;
    if (typeof v !== 'boolean') {
      this.issue(`${path}.${key}`, `expected true/false, got ${describe(v)}`);
      return undefined;
    }
    return v;
  }

  record(o: Obj, key: string, path: string): Obj | undefined {
    const v = o[key];
    if (v === undefined) return undefined;
    const r = asRecord(v);
    if (!r) this.issue(`${path}.${key}`, `expected a table of named entries, got ${describe(v)}`);
    return r;
  }

  array(o: Obj, key: string, path: string): LuaValue[] | undefined {
    const v = o[key];
    if (v === undefined) return undefined;
    const a = asArray(v);
    if (!a) this.issue(`${path}.${key}`, `expected a list, got ${describe(v)}`);
    return a;
  }
}

function describe(v: unknown): string {
  if (v === null) return 'nil';
  if (Array.isArray(v)) return 'a list';
  if (typeof v === 'object') return 'a table';
  return typeof v;
}
