import type { CharacterKey, UnixSeconds } from '../model/types';

/** One uploaded file, as stored in the browser (ADR-0006, docs/web-app.md). */
export interface ImportRecord {
  id: string;
  fileName: string;
  sizeBytes: number;
  importedAt: UnixSeconds;
  /** SHA-256 of rawText (hex), to detect re-uploads of the same file. */
  contentHash: string;
  /** The original file, exactly as uploaded. */
  rawText: string;
  /** Read at upload time, for listing without re-parsing. */
  summary: ImportSummary;
}

export interface ImportSummary {
  schemaVersion: number;
  addonVersion: string;
  exportedAt: UnixSeconds;
  characters: { key: CharacterKey; name: string; realm: string; updatedAt: UnixSeconds }[];
  itemCount: number;
  marketServerKeys: string[];
}

/** Storage for import records. The UI uses IndexedDB; tests use the in-memory version. */
export interface ImportLibrary {
  list(): Promise<ImportRecord[]>;
  put(record: ImportRecord): Promise<void>;
  delete(id: string): Promise<void>;
  clear(): Promise<void>;
}

export interface UserPrefs {
  prefsVersion: 1;
  activeCharacter: CharacterKey | 'all' | null;
  /** The recommendation strategy last chosen. */
  strategyId?: string;
  /** Per strategy id: the settings the user changed (validated against the strategy when used). */
  strategyParams?: Record<string, Record<string, number | boolean | string>>;
  /** The auction house last chosen on the Recommendations page ("<realm>-<faction>" or "<realm>-Neutral"). */
  auctionHouse?: string;
}

export const DEFAULT_PREFS: UserPrefs = { prefsVersion: 1, activeCharacter: null };
