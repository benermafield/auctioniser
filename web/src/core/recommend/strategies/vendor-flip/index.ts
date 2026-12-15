/**
 * Vendor flip: buy listings priced below what a vendor pays for the item, and sell them to a vendor.
 * No AH cut, no deposit, no waiting. See README.md in this folder.
 */
import { formatMoney } from '../../../format/money';
import type { Reason, Recommendation, RecommendationStrategy, StrategyResult } from '../../types';

const HOUR = 3600;

export const vendorFlipParams = {
  minProfit: {
    kind: 'number',
    label: 'Minimum profit per item',
    unit: 'copper',
    default: 100,
    min: 0,
    help: 'Vendor price minus what you pay, over all the listings bought.',
  },
  minMarginPercent: {
    kind: 'number',
    label: 'Minimum margin per listing',
    unit: 'percent',
    default: 5,
    min: 0,
    max: 100,
    help: 'Only buy listings at least this much below the vendor price.',
  },
  maxScanAgeHours: {
    kind: 'number',
    label: 'Ignore scans older than',
    unit: 'hours',
    default: 6,
    min: 1,
    max: 24 * 14,
    help: 'Cheap listings like these go fast.',
  },
} as const;

export const vendorFlip: RecommendationStrategy<typeof vendorFlipParams> = {
  id: 'vendor-flip',
  name: 'Vendor flip',
  description:
    'Buy listings priced below what a vendor pays for the item, then sell them to a vendor. Small but risk-free profits: no AH cut, no deposits, no waiting. Uses your latest Auctionator Full Scan.',
  version: 1,
  params: vendorFlipParams,
  requires: ['market.listings'],
  recommend(input, p): StrategyResult {
    const notes: Reason[] = [];
    const scan = input.market.listings;
    if (!scan) {
      notes.push({
        code: 'no-scan',
        severity: 'warning',
        message: `No Auctionator Full Scan for ${input.market.serverKey} yet.`,
      });
      return { recommendations: [], notes };
    }
    const ageHours = Math.max(0, (input.now - scan.scannedAt) / HOUR);
    if (ageHours > p.maxScanAgeHours) {
      notes.push({
        code: 'stale-scan',
        severity: 'warning',
        message: `The latest Full Scan is ${Math.round(ageHours)} hours old, more than the ${p.maxScanAgeHours} hours allowed.`,
      });
      return { recommendations: [], notes };
    }

    const recs: Recommendation[] = [];
    let unknownVendor = 0;
    for (const [itemKey, listings] of Object.entries(scan.items)) {
      const vendor = input.items[itemKey]?.vendorPrice;
      if (!vendor) {
        unknownVendor++;
        continue;
      }
      const limit = vendor * (1 - p.minMarginPercent / 100);
      const levels = listings.levels.filter((l) => l.unitPrice < limit);
      if (!levels.length) continue;
      const quantity = levels.reduce((n, l) => n + l.quantity, 0);
      const cost = levels.reduce((n, l) => n + l.quantity * l.unitPrice, 0);
      const revenue = quantity * vendor;
      const profit = revenue - cost;
      if (profit < p.minProfit || profit <= 0) continue;
      const maxUnitPrice = levels[levels.length - 1]!.unitPrice;
      const reasons: Reason[] = [
        {
          code: 'plan',
          message: `Buy ${quantity} at up to ${formatMoney(maxUnitPrice)} each (${formatMoney(cost)}), sell to a vendor for ${formatMoney(vendor)} each.`,
        },
        { code: 'profit', message: `Profit ${formatMoney(profit)}, with no AH cut or deposit.` },
      ];
      if (ageHours > 1) {
        reasons.push({
          code: 'stale-scan',
          severity: 'warning',
          message: `Listings are ${Math.round(ageHours)} hours old: they may be gone.`,
        });
      }
      const confidence = Math.max(0.3, 1 - ageHours / p.maxScanAgeHours / 2);
      recs.push({
        itemKey,
        action: 'buy',
        buy: { quantity, maxUnitPrice, cost, levels },
        sell: { to: 'vendor', unitPrice: vendor },
        expected: { revenue, ahCut: 0, deposit: 0, cost, profit },
        confidence,
        score: Math.round(profit * confidence),
        reasons,
        details: [
          { label: 'Vendor price', value: vendor, format: 'copper' },
          { label: 'Return', value: (profit / cost) * 100, format: 'percent' },
        ],
      });
    }
    recs.sort((a, b) => b.score - a.score || a.itemKey.localeCompare(b.itemKey));

    const gold = input.character.money;
    let planned = 0;
    if (gold !== undefined) {
      for (const r of recs) {
        r.withinBudget = planned + r.buy!.cost <= gold;
        if (r.withinBudget) planned += r.buy!.cost;
        else
          r.reasons.push({
            code: 'over-budget',
            severity: 'warning',
            message: 'Not enough gold after the better ones.',
          });
      }
      recs.sort((a, b) => Number(b.withinBudget) - Number(a.withinBudget));
    }
    notes.push({
      code: 'summary',
      message: `Checked ${Object.keys(scan.items).length} items: ${recs.length} sell to a vendor for more than they cost.${unknownVendor ? ` ${unknownVendor} have no known vendor price.` : ''}`,
    });
    return { recommendations: recs, notes, budget: { gold, spendable: gold, planned } };
  },
};
