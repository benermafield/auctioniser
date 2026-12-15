import type { ImportLibrary, ImportRecord } from './types';

const DB_NAME = 'auctioniser';
const DB_VERSION = 1;
const STORE = 'imports';

/** Import records in IndexedDB (one object store, keyed by id). */
export class IndexedDbLibrary implements ImportLibrary {
  private dbPromise: Promise<IDBDatabase> | undefined;

  private db(): Promise<IDBDatabase> {
    this.dbPromise ??= new Promise((resolve, reject) => {
      const req = indexedDB.open(DB_NAME, DB_VERSION);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains(STORE)) db.createObjectStore(STORE, { keyPath: 'id' });
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
    return this.dbPromise;
  }

  private async run<T>(mode: IDBTransactionMode, fn: (store: IDBObjectStore) => IDBRequest<T>): Promise<T> {
    const db = await this.db();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE, mode);
      const req = fn(tx.objectStore(STORE));
      tx.oncomplete = () => resolve(req.result);
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
  }

  list(): Promise<ImportRecord[]> {
    return this.run('readonly', (s) => s.getAll() as IDBRequest<ImportRecord[]>);
  }
  async put(record: ImportRecord): Promise<void> {
    await this.run('readwrite', (s) => s.put(record));
  }
  async delete(id: string): Promise<void> {
    await this.run('readwrite', (s) => s.delete(id));
  }
  async clear(): Promise<void> {
    await this.run('readwrite', (s) => s.clear());
  }
}
