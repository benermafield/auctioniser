import { useMemo, useState } from 'react';

export type SortDir = 'asc' | 'desc';

/** Client-side table sorting by a named column accessor. */
export function useSort<T, K extends string>(
  rows: T[],
  accessors: Record<K, (row: T) => string | number | undefined>,
  initial: K,
) {
  const [key, setKey] = useState<K>(initial);
  const [dir, setDir] = useState<SortDir>('asc');

  const sorted = useMemo(() => {
    const get = accessors[key];
    const out = [...rows].sort((a, b) => {
      const va = get(a);
      const vb = get(b);
      if (va === vb) return 0;
      if (va === undefined) return 1; // blanks last
      if (vb === undefined) return -1;
      const cmp =
        typeof va === 'number' && typeof vb === 'number' ? va - vb : String(va).localeCompare(String(vb));
      return dir === 'asc' ? cmp : -cmp;
    });
    return out;
  }, [rows, accessors, key, dir]);

  const toggle = (k: K) => {
    if (k === key) setDir(dir === 'asc' ? 'desc' : 'asc');
    else {
      setKey(k);
      setDir('asc');
    }
  };
  const indicator = (k: K) => (k === key ? (dir === 'asc' ? ' ▲' : ' ▼') : '');
  return { sorted, toggle, indicator };
}
