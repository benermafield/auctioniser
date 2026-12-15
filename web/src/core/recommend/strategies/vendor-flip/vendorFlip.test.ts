import { describe, expect, it } from 'vitest';
import { defaultParams } from '../../params';
import { ladder, listing, makeInput } from '../../testing/makeInput';
import { vendorFlip, vendorFlipParams } from '.';

describe('vendor flip', () => {
  it('buys listings under the vendor price', () => {
    const input = makeInput({
      money: 1_000_000,
      items: { '1': listing(ladder([50, 10], [90, 5], [99, 5], [150, 20])), '2': listing(ladder([120, 5])) },
      info: { '1': { vendorPrice: 100 }, '2': { vendorPrice: 100 } },
    });
    const result = vendorFlip.recommend(input, defaultParams(vendorFlipParams));
    expect(result.recommendations).toHaveLength(1);
    const r = result.recommendations[0]!;
    // 99c isn't 5% under 1s, so only the first two levels.
    expect(r.buy).toMatchObject({ quantity: 15, maxUnitPrice: 90, cost: 950 });
    expect(r.sell).toEqual({ to: 'vendor', unitPrice: 100 });
    expect(r.expected!.profit).toBe(550);
  });
});
