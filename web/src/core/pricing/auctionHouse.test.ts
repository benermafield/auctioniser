import { describe, expect, it } from 'vitest';
import { ahCutRate, depositPerUnit, saleProceeds } from './auctionHouse';

describe('auction house maths', () => {
  it('uses a higher cut at the neutral auction house', () => {
    expect(ahCutRate('Stonemere-Alliance')).toBe(0.05);
    expect(ahCutRate('Stonemere-Neutral')).toBe(0.15);
  });

  it('bases deposits on the vendor price and duration', () => {
    expect(depositPerUnit(400, '2h')).toBe(20);
    expect(depositPerUnit(400, '24h')).toBe(240);
    expect(depositPerUnit(undefined, '24h')).toBeUndefined();
  });

  it('takes the cut from sales', () => {
    expect(saleProceeds(1000, 3, 0.05)).toEqual({ revenue: 3000, ahCut: 150, net: 2850 });
  });
});
