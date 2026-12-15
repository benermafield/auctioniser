/**
 * Keeps fixtures/strategy-parity.lua in step with the TypeScript strategies. The addon's tests check
 * the Lua port against the same file, so a change on either side fails one of the suites (ADR-0010).
 *
 * After an intended change to a strategy, regenerate: `npm run parity:update`.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { fixture } from '../../../test/fixtures';
import { buildGolden, runCase, toLua } from './golden';
import { PARITY_CASES } from './cases';

const GOLDEN = fileURLToPath(new URL('../../../../../fixtures/strategy-parity.lua', import.meta.url));

describe('strategy parity file', () => {
  it('every case runs and most find something', () => {
    let withResults = 0;
    for (const c of PARITY_CASES) {
      const r = runCase(c, fixture);
      expect(r.notes.length, c.name).toBeGreaterThan(0);
      if (r.recommendations.length) withResults++;
    }
    expect(withResults).toBeGreaterThanOrEqual(PARITY_CASES.length - 3);
  });

  it('fixtures/strategy-parity.lua matches the strategies', () => {
    const text = toLua(buildGolden(fixture));
    if (process.env.UPDATE_PARITY) {
      writeFileSync(GOLDEN, text);
      return;
    }
    let current = '';
    try {
      current = readFileSync(GOLDEN, 'utf8');
    } catch {
      // missing: reported below
    }
    expect(
      current === text,
      'fixtures/strategy-parity.lua is out of date: run `npm run parity:update` in web/, review the diff, and make the addon tests pass',
    ).toBe(true);
  });
});
