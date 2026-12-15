/**
 * All stored import records → merged Dataset + a status for each record.
 */
import { loadExport, type LoadResult } from '../import/loadExport';
import type { ImportRecord } from '../persistence/types';
import type { Issue } from '../schema/read';
import { mergeSnapshots, type Dataset, type MergeInput } from './merge';

export type RecordStatus =
  { kind: 'in-use'; contributions: number } | { kind: 'superseded' } | { kind: 'error'; message: string };

export interface LibraryView {
  dataset: Dataset;
  status: Record<string, RecordStatus>;
  issues: Record<string, Issue[]>;
}

export type Loader = (record: ImportRecord) => LoadResult;

/** Parsing is the expensive part; records never change, so cache by id + hash. */
export function createCachedLoader(): Loader {
  const cache = new Map<string, LoadResult>();
  return (record) => {
    const key = `${record.id}:${record.contentHash}`;
    let result = cache.get(key);
    if (!result) {
      result = loadExport(record.rawText);
      cache.set(key, result);
    }
    return result;
  };
}

export function buildLibraryView(records: readonly ImportRecord[], load: Loader): LibraryView {
  const inputs: MergeInput[] = [];
  const status: Record<string, RecordStatus> = {};
  const issues: Record<string, Issue[]> = {};

  for (const record of records) {
    const result = load(record);
    if (result.ok) {
      inputs.push({ importId: record.id, importedAt: record.importedAt, snapshot: result.snapshot });
      issues[record.id] = result.issues;
    } else {
      status[record.id] = { kind: 'error', message: result.message };
    }
  }

  const dataset = mergeSnapshots(inputs);
  for (const { importId } of inputs) {
    const n = dataset.contributions[importId] ?? 0;
    status[importId] = n > 0 ? { kind: 'in-use', contributions: n } : { kind: 'superseded' };
  }
  return { dataset, status, issues };
}
