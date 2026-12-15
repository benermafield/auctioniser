import { describe, expect, it } from 'vitest';
import { defaultParams, sanitiseParams } from './params';
import { strategies, strategyById } from './registry';
import { decodeSettings, encodeSettings } from './settingsString';
import type { ParamValue } from './types';

describe('settings string', () => {
  const flipping = strategyById('flipping');

  it('writes only what differs from the defaults', () => {
    expect(encodeSettings(flipping, defaultParams(flipping.params))).toBe('AUC1:flipping:');
    const p = { ...defaultParams(flipping.params), reservePercent: 25, minProfit: 20000, duration: '24h' };
    expect(encodeSettings(flipping, p)).toBe('AUC1:flipping:reservePercent=25,minProfit=20000,duration=24h');
  });

  it('round-trips every strategy', () => {
    for (const s of strategies) {
      const p: Record<string, ParamValue> = defaultParams(s.params);
      for (const [key, def] of Object.entries(s.params)) {
        if (def.kind === 'number') p[key] = def.max ?? def.default + 1;
        if (def.kind === 'select') p[key] = def.options[def.options.length - 1]!.value;
      }
      const d = decodeSettings(encodeSettings(s, p), strategies);
      expect(d.ok).toBe(true);
      if (d.ok) {
        expect(d.strategyId).toBe(s.id);
        expect(d.warnings).toEqual([]);
        expect(sanitiseParams(s.params, d.params)).toEqual(p);
      }
    }
  });

  it('clamps, skips and explains bad values', () => {
    const d = decodeSettings(
      'AUC1:flipping:reservePercent=150,duration=12h,minProfit=1e5,nope=1',
      strategies,
    );
    expect(d).toMatchObject({ ok: true, params: { reservePercent: 100 } });
    if (d.ok) expect(d.warnings).toHaveLength(4);
  });

  it('rejects other text', () => {
    expect(decodeSettings('AUC2:flipping:', strategies).ok).toBe(false);
    expect(decodeSettings('AUC1:unknown:', strategies).ok).toBe(false);
    expect(decodeSettings('reservePercent=25', strategies).ok).toBe(false);
  });
});
