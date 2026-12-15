import { describe, expect, it } from 'vitest';
import { fixture } from '../../test/fixtures';
import { createImportRecord } from '../import/createRecord';
import { createBackup, parseBackup } from './backup';
import { DEFAULT_PREFS } from './types';

describe('backup', () => {
  it('round-trips records and prefs', async () => {
    const r = await createImportRecord('Auctioniser.lua', fixture('export-v1-basic.lua'), 100, () => 'id-1');
    if (!r.ok) throw new Error(r.message);
    const backup = createBackup([r.record], { ...DEFAULT_PREFS, activeCharacter: 'all' }, 200);
    const back = parseBackup(JSON.stringify(backup));
    expect(back.imports[0]).toEqual(r.record);
    expect(back.prefs.activeCharacter).toBe('all');
  });

  it('rejects other JSON', () => {
    expect(() => parseBackup('{"a":1}')).toThrow(/not an Auctioniser backup/);
    expect(() => parseBackup('nope')).toThrow(/not valid JSON/);
  });
});

describe('createImportRecord', () => {
  it('summarises the file and hashes its content', async () => {
    const text = fixture('export-v1-basic.lua');
    const r = await createImportRecord('Auctioniser.lua', text, 100, () => 'id-1');
    if (!r.ok) throw new Error(r.message);
    expect(r.record.summary.characters).toHaveLength(2);
    expect(r.record.summary.marketServerKeys).toEqual(['Stonemere-Alliance']);
    expect(r.record.contentHash).toMatch(/^[0-9a-f]{64}$/);
    expect(r.record.sizeBytes).toBe(Buffer.byteLength(text));
  });
});
