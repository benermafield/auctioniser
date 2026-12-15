import { DEFAULT_PREFS, type UserPrefs } from './types';

const KEY = 'auctioniser.prefs';

/** Minimal key-value storage, so prefs can be tested without a browser. */
export interface KeyValueStorage {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

export function loadPrefs(storage: KeyValueStorage): UserPrefs {
  try {
    const raw = storage.getItem(KEY);
    if (!raw) return DEFAULT_PREFS;
    const parsed = JSON.parse(raw) as Partial<UserPrefs>;
    // Future: migrate older prefsVersion values here.
    return { ...DEFAULT_PREFS, ...parsed, prefsVersion: 1 };
  } catch {
    return DEFAULT_PREFS;
  }
}

export function savePrefs(storage: KeyValueStorage, prefs: UserPrefs): void {
  storage.setItem(KEY, JSON.stringify(prefs));
}

export function clearPrefs(storage: KeyValueStorage): void {
  storage.removeItem(KEY);
}
