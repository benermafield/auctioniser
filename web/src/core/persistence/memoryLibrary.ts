import type { ImportLibrary, ImportRecord } from './types';

export class MemoryLibrary implements ImportLibrary {
  private records = new Map<string, ImportRecord>();

  async list(): Promise<ImportRecord[]> {
    return [...this.records.values()];
  }
  async put(record: ImportRecord): Promise<void> {
    this.records.set(record.id, record);
  }
  async delete(id: string): Promise<void> {
    this.records.delete(id);
  }
  async clear(): Promise<void> {
    this.records.clear();
  }
}
