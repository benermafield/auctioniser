/**
 * Export schema versions and migrations.
 *
 * To change the export format incompatibly:
 *  1. bump CURRENT_SCHEMA_VERSION,
 *  2. add `MIGRATIONS[old]` converting a raw vOld object into raw vOld+1,
 *  3. update model/normalise.ts for the new layout,
 *  4. update docs/export-format.md and add a fixture for the new version (keep the old ones).
 */
import type { Obj } from './read';

export const CURRENT_SCHEMA_VERSION = 1;
export const OLDEST_SUPPORTED_SCHEMA_VERSION = 1;

/** MIGRATIONS[n] turns a raw version-n export into a raw version-(n+1) export. */
export const MIGRATIONS: Record<number, (raw: Obj) => Obj> = {};

export function migrateToCurrent(raw: Obj, fromVersion: number): Obj {
  let data = raw;
  for (let v = fromVersion; v < CURRENT_SCHEMA_VERSION; v++) {
    const step = MIGRATIONS[v];
    if (!step) throw new Error(`No migration from schema version ${v}`);
    data = { ...step(data), schemaVersion: v + 1 };
  }
  return data;
}
