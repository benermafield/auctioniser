/**
 * "Export everything" / "Import backup": all import records + prefs as one JSON file.
 */
import type { ImportRecord, UserPrefs } from './types';

export const BACKUP_FORMAT = 'auctioniser-backup';
export const BACKUP_VERSION = 1;

export interface Backup {
  format: typeof BACKUP_FORMAT;
  version: number;
  exportedAt: number;
  imports: ImportRecord[];
  prefs: UserPrefs;
}

export function createBackup(imports: ImportRecord[], prefs: UserPrefs, now: number): Backup {
  return { format: BACKUP_FORMAT, version: BACKUP_VERSION, exportedAt: now, imports, prefs };
}

export function parseBackup(text: string): Backup {
  let data: unknown;
  try {
    data = JSON.parse(text);
  } catch {
    throw new Error('This is not an Auctioniser backup file (not valid JSON).');
  }
  const b = data as Partial<Backup>;
  if (b?.format !== BACKUP_FORMAT || typeof b.version !== 'number' || !Array.isArray(b.imports)) {
    throw new Error('This is not an Auctioniser backup file.');
  }
  if (b.version > BACKUP_VERSION) {
    throw new Error('This backup was made by a newer version of the site. Refresh the page and try again.');
  }
  for (const r of b.imports) {
    if (typeof r?.id !== 'string' || typeof r.rawText !== 'string' || typeof r.fileName !== 'string') {
      throw new Error('The backup file is damaged (an import record is incomplete).');
    }
  }
  return b as Backup;
}
