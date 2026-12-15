/**
 * Turn an uploaded file's text into an ImportRecord (or a user-facing error).
 */
import type { Snapshot, UnixSeconds } from '../model/types';
import type { ImportRecord, ImportSummary } from '../persistence/types';
import type { Issue } from '../schema/read';
import { loadExport } from './loadExport';

export type CreateRecordResult =
  { ok: true; record: ImportRecord; snapshot: Snapshot; issues: Issue[] } | { ok: false; message: string };

export async function createImportRecord(
  fileName: string,
  text: string,
  now: UnixSeconds,
  newId: () => string = () => crypto.randomUUID(),
): Promise<CreateRecordResult> {
  const result = loadExport(text);
  if (!result.ok) return { ok: false, message: result.message };
  const record: ImportRecord = {
    id: newId(),
    fileName,
    sizeBytes: new TextEncoder().encode(text).length,
    importedAt: now,
    contentHash: await sha256Hex(text),
    rawText: text,
    summary: summarise(result.snapshot),
  };
  return { ok: true, record, snapshot: result.snapshot, issues: result.issues };
}

export function summarise(s: Snapshot): ImportSummary {
  return {
    schemaVersion: s.schemaVersion,
    addonVersion: s.addonVersion,
    exportedAt: s.exportedAt,
    characters: s.characters.map((c) => ({
      key: c.key,
      name: c.name,
      realm: c.realm,
      updatedAt: c.updatedAt,
    })),
    itemCount: Object.keys(s.items).length,
    marketServerKeys: s.markets.map((m) => m.serverKey),
  };
}

export async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}
