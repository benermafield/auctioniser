import { describe, expect, it } from 'vitest';
import { formatMoney } from './money';

describe('formatMoney', () => {
  it('formats copper as g/s/c', () => {
    expect(formatMoney(0)).toBe('0c');
    expect(formatMoney(5)).toBe('5c');
    expect(formatMoney(1500)).toBe('15s');
    expect(formatMoney(1234567)).toBe('123g 45s 67c');
    expect(formatMoney(100000000)).toBe('10,000g');
    expect(formatMoney(-250)).toBe('-2s 50c');
  });
});
