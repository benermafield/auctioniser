/**
 * App state: the import library (IndexedDB) + prefs (localStorage), and the
 * derived LibraryView (merged dataset + per-file status). Derived data is
 * computed, never stored (ADR-0006).
 */
import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import { nowSeconds } from '../../core/format/time';
import { createImportRecord } from '../../core/import/createRecord';
import { buildLibraryView, createCachedLoader, type LibraryView } from '../../core/merge/libraryView';
import type { CharacterKey } from '../../core/model/types';
import { createBackup, parseBackup, type Backup } from '../../core/persistence/backup';
import { IndexedDbLibrary } from '../../core/persistence/indexedDbLibrary';
import { clearPrefs, loadPrefs, savePrefs } from '../../core/persistence/prefs';
import { DEFAULT_PREFS, type ImportRecord, type UserPrefs } from '../../core/persistence/types';

export interface FileResult {
  fileName: string;
  ok: boolean;
  message: string;
}

export interface AppData {
  /** null while loading from IndexedDB. */
  records: ImportRecord[] | null;
  storageError: string | null;
  view: LibraryView;
  prefs: UserPrefs;
  /** The selected character, falling back to the most recently updated one. */
  activeCharacter: CharacterKey | 'all' | null;
  setActiveCharacter(key: CharacterKey | 'all'): void;
  updatePrefs(change: Partial<UserPrefs>): void;
  addFiles(files: { name: string; text: string }[]): Promise<FileResult[]>;
  deleteRecord(id: string): Promise<void>;
  deleteRecords(ids: string[]): Promise<void>;
  clearAll(options: { keepPrefs: boolean }): Promise<void>;
  exportBackup(): Backup;
  importBackup(text: string): Promise<FileResult>;
}

const library = new IndexedDbLibrary();
const loader = createCachedLoader();

const Ctx = createContext<AppData | null>(null);

export function useAppData(): AppData {
  const v = useContext(Ctx);
  if (!v) throw new Error('useAppData must be used inside <AppDataProvider>');
  return v;
}

function byImportedAt(a: ImportRecord, b: ImportRecord) {
  return b.importedAt - a.importedAt;
}

export function AppDataProvider({ children }: { children: ReactNode }) {
  const [records, setRecords] = useState<ImportRecord[] | null>(null);
  const [storageError, setStorageError] = useState<string | null>(null);
  const [prefs, setPrefs] = useState<UserPrefs>(() => loadPrefs(localStorage));

  const applyList = useCallback((list: Promise<ImportRecord[]>) => {
    return list.then(
      (rs) => {
        setRecords(rs.sort(byImportedAt));
        setStorageError(null);
      },
      (e: unknown) => {
        setRecords([]);
        setStorageError(
          `Your browser's local storage isn't available, so uploads can't be kept: ${String(e)}`,
        );
      },
    );
  }, []);

  const refresh = useCallback(() => applyList(library.list()), [applyList]);

  // Initial load from IndexedDB (an external system), updating state when it answers.
  useEffect(() => {
    void applyList(library.list());
  }, [applyList]);

  const updatePrefs = useCallback((change: Partial<UserPrefs>) => {
    setPrefs((p) => {
      const next = { ...p, ...change };
      savePrefs(localStorage, next);
      return next;
    });
  }, []);

  const view = useMemo(() => buildLibraryView(records ?? [], loader), [records]);

  const activeCharacter = useMemo(() => {
    const chars = view.dataset.characters;
    const chosen = prefs.activeCharacter;
    if (chosen === 'all' || (chosen && chars.some((c) => c.key === chosen))) return chosen;
    return chars[0]?.key ?? null;
  }, [prefs.activeCharacter, view.dataset.characters]);

  const addFiles = useCallback(
    async (files: { name: string; text: string }[]): Promise<FileResult[]> => {
      const existing = await library.list();
      const hashes = new Set(existing.map((r) => r.contentHash));
      const results: FileResult[] = [];
      for (const f of files) {
        const r = await createImportRecord(f.name, f.text, nowSeconds());
        if (!r.ok) {
          results.push({ fileName: f.name, ok: false, message: r.message });
          continue;
        }
        if (hashes.has(r.record.contentHash)) {
          results.push({
            fileName: f.name,
            ok: false,
            message: 'Identical to a file you already uploaded, so skipped.',
          });
          continue;
        }
        await library.put(r.record);
        hashes.add(r.record.contentHash);
        const names = r.snapshot.characters.map((c) => c.name).join(', ') || 'no characters';
        const warn = r.issues.length ? ` ${r.issues.length} entries had problems and were skipped.` : '';
        results.push({ fileName: f.name, ok: true, message: `Imported: ${names}.${warn}` });
      }
      await refresh();
      return results;
    },
    [refresh],
  );

  const deleteRecords = useCallback(
    async (ids: string[]) => {
      for (const id of ids) await library.delete(id);
      await refresh();
    },
    [refresh],
  );

  const deleteRecord = useCallback((id: string) => deleteRecords([id]), [deleteRecords]);

  const clearAll = useCallback(
    async ({ keepPrefs }: { keepPrefs: boolean }) => {
      await library.clear();
      if (!keepPrefs) {
        clearPrefs(localStorage);
        setPrefs(DEFAULT_PREFS);
      }
      await refresh();
    },
    [refresh],
  );

  const exportBackup = useCallback(() => createBackup(records ?? [], prefs, nowSeconds()), [records, prefs]);

  const importBackup = useCallback(
    async (text: string): Promise<FileResult> => {
      let backup: Backup;
      try {
        backup = parseBackup(text);
      } catch (e) {
        return { fileName: 'backup', ok: false, message: (e as Error).message };
      }
      const existing = new Set((await library.list()).map((r) => r.contentHash));
      let added = 0;
      for (const r of backup.imports) {
        if (existing.has(r.contentHash)) continue;
        await library.put(r);
        added++;
      }
      updatePrefs(backup.prefs);
      await refresh();
      return {
        fileName: 'backup',
        ok: true,
        message: `Restored ${added} file(s) (${backup.imports.length - added} already present) and your settings.`,
      };
    },
    [refresh, updatePrefs],
  );

  const value: AppData = {
    records,
    storageError,
    view,
    prefs,
    activeCharacter,
    setActiveCharacter: (key) => updatePrefs({ activeCharacter: key }),
    updatePrefs,
    addFiles,
    deleteRecord,
    deleteRecords,
    clearAll,
    exportBackup,
    importBackup,
  };
  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}
