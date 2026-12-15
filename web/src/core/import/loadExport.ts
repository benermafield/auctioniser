/**
 * The import stages for one file: parse → check envelope → migrate → normalise.
 * Pure: text in, Snapshot (or a user-facing error) out.
 */
import { normaliseV1 } from '../model/normalise';
import type { Snapshot } from '../model/types';
import {
  CURRENT_SCHEMA_VERSION,
  migrateToCurrent,
  OLDEST_SUPPORTED_SCHEMA_VERSION,
} from '../schema/migrations';
import { isObj, type Issue } from '../schema/read';
import { LuaParseError, parseSavedVariables } from './luaParser';

export const SAVED_VARIABLE_NAME = 'AuctioniserDB';

export type LoadErrorCode = 'parse-error' | 'not-auctioniser' | 'too-new' | 'too-old' | 'invalid';

export type LoadResult =
  { ok: true; snapshot: Snapshot; issues: Issue[] } | { ok: false; code: LoadErrorCode; message: string };

export function loadExport(text: string): LoadResult {
  let parsed;
  try {
    parsed = parseSavedVariables(text);
  } catch (e) {
    const detail = e instanceof LuaParseError ? e.message : String(e);
    return {
      ok: false,
      code: 'parse-error',
      message: `This file couldn't be read as a WoW SavedVariables file: ${detail}`,
    };
  }

  const db = parsed[SAVED_VARIABLE_NAME];
  if (!isObj(db)) {
    return {
      ok: false,
      code: 'not-auctioniser',
      message:
        "This doesn't look like an Auctioniser file. Upload Auctioniser.lua from your WTF/Account/<ACCOUNT>/SavedVariables folder.",
    };
  }

  const version = db['schemaVersion'];
  if (typeof version !== 'number' || !Number.isInteger(version)) {
    return { ok: false, code: 'invalid', message: 'The file has no valid schemaVersion.' };
  }
  if (version > CURRENT_SCHEMA_VERSION) {
    return {
      ok: false,
      code: 'too-new',
      message: `This file was made by a newer version of the addon (format v${version}). Refresh this page to get the latest site.`,
    };
  }
  if (version < OLDEST_SUPPORTED_SCHEMA_VERSION) {
    return {
      ok: false,
      code: 'too-old',
      message: `This file was made by an old version of the addon (format v${version}). Please update the addon, /reload, and upload again.`,
    };
  }

  const migrated = migrateToCurrent(db, version);
  const { snapshot, issues } = normaliseV1(migrated);
  return { ok: true, snapshot, issues };
}
