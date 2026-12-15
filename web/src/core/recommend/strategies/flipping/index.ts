/**
 * Flipping: buy listings below the item's usual price and relist them at (up to) that price.
 * See README.md in this folder for the idea, the maths and known weaknesses.
 */
import { formatMoney } from '../../../format/money';
import { historyStats, ladderMedian, type HistoryStats } from '../../../market/stats';
import type { Copper, ItemInfo, ItemListings, PriceLevel } from '../../../model/types';
import { AUCTION_DURATIONS, depositPerUnit, type AuctionDuration } from '../../../pricing/auctionHouse';
import { heldCount } from '../../input';
import type {
  Detail,
  ParamValues,
  Reason,
  Recommendation,
  RecommendationStrategy,
  StrategyInput,
  StrategyResult,
} from '../../types';

const HOUR = 3600;

export const flippingParams = {
  reservePercent: {
    kind: 'number',
    label: 'Keep in reserve',
    unit: 'percent',
    default: 20,
    min: 0,
    max: 100,
    help: "Share of the character's gold that is never planned for. A safety margin for everything else you need gold for.",
  },
  maxItemPercent: {
    kind: 'number',
    label: 'Most to put into one item',
    unit: 'percent',
    default: 25,
    min: 1,
    max: 100,
    help: "Cost plus headroom for one item, as a share of the character's gold. Spreads the risk over several items.",
  },
  headroomPercent: {
    kind: 'number',
    label: 'Headroom to defend a flip',
    unit: 'percent',
    default: 50,
    min: 0,
    max: 300,
    help: 'Extra gold set aside per item, as a share of its cost, to buy out new cheap listings that undercut you while you wait to sell.',
  },
  minProfit: {
    kind: 'number',
    label: 'Minimum profit per item',
    unit: 'copper',
    default: 10000,
    min: 0,
    help: 'After the AH cut and expected lost deposits.',
  },
  minReturnPercent: {
    kind: 'number',
    label: 'Minimum return',
    unit: 'percent',
    default: 15,
    min: 0,
    max: 1000,
    help: 'Profit as a share of what you spend.',
  },
  relistAtPercent: {
    kind: 'number',
    label: 'Relist at most at',
    unit: 'percent',
    default: 100,
    min: 50,
    max: 200,
    help: "Highest relist price, as a share of the item's market value. Above 100% is betting the price will rise.",
  },
  lookbackDays: {
    kind: 'number',
    label: 'Price history to use',
    unit: 'days',
    default: 14,
    min: 3,
    max: 21,
    help: "Days of Auctionator's daily lowest prices that make up the market value.",
  },
  minHistoryDays: {
    kind: 'number',
    label: 'Days of history needed',
    unit: 'days',
    default: 4,
    min: 1,
    max: 21,
    help: "With fewer days, the market value is guessed from today's listings instead, at much lower confidence.",
  },
  maxVolatilityPercent: {
    kind: 'number',
    label: 'Skip items that swing more than',
    unit: 'percent',
    default: 40,
    min: 5,
    max: 200,
    help: 'Typical day-to-day price swing, as a share of the market value.',
  },
  maxDaysToSell: {
    kind: 'number',
    label: 'Longest expected time to sell',
    unit: 'days',
    default: 5,
    min: 1,
    max: 60,
    help: "Estimated from how much the number listed changes day to day (Auctionator's history). Items without that data aren't limited, but get lower confidence.",
  },
  duration: {
    kind: 'select',
    label: 'Relist duration',
    default: '8h',
    options: AUCTION_DURATIONS.map((d) => ({ value: d, label: d })),
    help: 'Longer auctions cost a bigger deposit (lost if the auction expires) but are seen by more buyers.',
  },
  expectedRelists: {
    kind: 'number',
    label: 'Expected expiries before selling',
    default: 1,
    min: 0,
    max: 10,
    step: 0.5,
    help: 'Each expiry loses the deposit. 1 means you expect to post everything twice.',
  },
  maxScanAgeHours: {
    kind: 'number',
    label: 'Ignore scans older than',
    unit: 'hours',
    default: 24,
    min: 1,
    max: 24 * 14,
    help: 'Listings change fast. Re-scan with Auctionator before buying.',
  },
} as const;

type Params = ParamValues<typeof flippingParams>;

/** Share of the day-to-day change in listed quantity assumed to be sales. */
const SALES_SHARE_OF_TURNOVER = 0.5;
/** Other sellers from which a market counts as crowded. */
const CROWDED_SELLERS = 8;

interface Candidate {
  /** Listings bought: levels[0..count-1]. */
  count: number;
  relistAt: Copper;
  quantity: number;
  cost: Copper;
  revenue: Copper;
  ahCut: Copper;
  deposit: Copper;
  profit: Copper;
  returnRate: number;
  daysToSell?: number;
  reserve: Copper;
}

interface MarketValue {
  value: Copper;
  stats?: HistoryStats;
  fromListings: boolean;
}

function marketValue(
  input: StrategyInput,
  itemKey: string,
  listings: ItemListings,
  p: Params,
): MarketValue | undefined {
  const history = listings.history ?? input.market.prices[itemKey]?.history;
  const stats = historyStats(history, input.now, { lookbackDays: p.lookbackDays });
  if (stats && stats.days >= p.minHistoryDays)
    return { value: stats.marketValue, stats, fromListings: false };
  const fromLadder = ladderMedian(listings.levels);
  if (fromLadder === undefined) return undefined;
  return { value: fromLadder, stats, fromListings: true };
}

/**
 * Every way to flip this item: buy the cheapest k price levels and relist just under the next one
 * (or at the price cap). Returns the most profitable that meets every limit.
 */
function bestCandidate(
  levels: readonly PriceLevel[],
  truncated: boolean,
  cap: Copper,
  ctx: {
    cutRate: number;
    depositEach: Copper;
    p: Params;
    demandPerDay?: number;
    held: number;
    maxSpend?: Copper;
  },
): { best?: Candidate; blocked: Set<string> } {
  const { p } = ctx;
  const blocked = new Set<string>();
  let best: Candidate | undefined;
  let quantity = 0;
  let cost = 0;
  for (let count = 1; count <= levels.length; count++) {
    const bought = levels[count - 1]!;
    if (bought.unitPrice >= cap) break;
    quantity += bought.quantity;
    cost += bought.unitPrice * bought.quantity;
    const next = levels[count];
    // With a capped ladder, what lies beyond the last kept level is unknown: don't plan past it.
    if (!next && truncated) break;
    const relistAt = next ? Math.min(next.unitPrice - 1, cap) : cap;
    if (relistAt <= bought.unitPrice) continue;

    const revenue = relistAt * quantity;
    const ahCut = Math.round(revenue * ctx.cutRate);
    const deposit = Math.round(quantity * ctx.depositEach * p.expectedRelists);
    const profit = revenue - ahCut - deposit - cost;
    const returnRate = cost > 0 ? profit / cost : 0;
    const daysToSell = ctx.demandPerDay ? (quantity + ctx.held) / ctx.demandPerDay : undefined;
    const reserve = Math.round((cost * p.headroomPercent) / 100);

    if (profit < p.minProfit || profit <= 0) blocked.add('margin');
    else if (returnRate * 100 < p.minReturnPercent) blocked.add('margin');
    else if (daysToSell !== undefined && daysToSell > p.maxDaysToSell) blocked.add('slow');
    else if (ctx.maxSpend !== undefined && cost + reserve > ctx.maxSpend) blocked.add('expensive');
    else if (!best || profit > best.profit) {
      best = {
        count,
        relistAt,
        quantity,
        cost,
        revenue,
        ahCut,
        deposit,
        profit,
        returnRate,
        daysToSell,
        reserve,
      };
    }
  }
  return { best, blocked };
}

function clamp(x: number, lo: number, hi: number) {
  return Math.min(hi, Math.max(lo, x));
}

function recommendItem(
  input: StrategyInput,
  itemKey: string,
  listings: ItemListings,
  info: ItemInfo | undefined,
  p: Params,
  scanAgeHours: number,
  gold: Copper | undefined,
  skipped: Record<string, number>,
): Recommendation | undefined {
  const skip = (why: string) => {
    skipped[why] = (skipped[why] ?? 0) + 1;
    return undefined;
  };
  if (listings.levels.length === 0) return skip('nothing to buy');
  const mv = marketValue(input, itemKey, listings, p);
  if (!mv || mv.value <= 0) return skip('no market value');
  const volatility = mv.stats?.volatility ?? 0;
  if (!mv.fromListings && volatility * 100 > p.maxVolatilityPercent) return skip('too volatile');

  const cap = Math.floor((mv.value * p.relistAtPercent) / 100);
  if (listings.levels[0]!.unitPrice >= cap) return skip('no cheap listings');

  const duration = p.duration as AuctionDuration;
  const depositEach = depositPerUnit(info?.vendorPrice, duration);
  const turnover = mv.stats?.turnover;
  const demandPerDay = turnover && turnover > 0 ? turnover * SALES_SHARE_OF_TURNOVER : undefined;
  const held = heldCount(input.holdings.get(itemKey)) + (listings.own ?? 0);
  const maxSpend = gold !== undefined ? Math.floor((gold * p.maxItemPercent) / 100) : undefined;

  const { best, blocked } = bestCandidate(
    listings.levels,
    (listings.levelCount ?? 0) > listings.levels.length,
    cap,
    {
      cutRate: input.market.cutRate,
      depositEach: depositEach ?? 0,
      p,
      demandPerDay,
      held,
      maxSpend,
    },
  );
  if (!best) {
    if (blocked.has('expensive')) return skip('too expensive for your gold');
    if (blocked.has('slow')) return skip('would take too long to sell');
    return skip('not enough profit');
  }

  const bought = listings.levels.slice(0, best.count);
  const maxUnitPrice = bought[bought.length - 1]!.unitPrice;
  const reasons: Reason[] = [];
  const money = formatMoney;
  const pct = (x: number) => `${Math.round(x * 100)}%`;

  reasons.push({
    code: 'plan',
    message: `Buy ${best.quantity} at up to ${money(maxUnitPrice)} each (${money(best.cost)}), relist at ${money(best.relistAt)}.`,
  });
  if (mv.fromListings) {
    reasons.push({
      code: 'little-history',
      severity: 'warning',
      message: `Only ${mv.stats?.days ?? 0} days of price history, so the market value (${money(mv.value)}) is guessed from today's listings.`,
    });
  } else {
    reasons.push({
      code: 'market-value',
      message: `Market value ${money(mv.value)}: the usual daily lowest price over ${mv.stats!.days} days${mv.stats!.outliers ? ` (${mv.stats!.outliers} odd days ignored)` : ''}.`,
    });
  }
  reasons.push({
    code: 'profit',
    message: `Profit ${money(best.profit)} (${pct(best.returnRate)} return) after the ${pct(input.market.cutRate)} AH cut${best.deposit ? ` and ${money(best.deposit)} of lost deposits` : ''}.`,
  });
  if (best.reserve > 0) {
    reasons.push({
      code: 'headroom',
      message: `Set aside ${money(best.reserve)} more to buy out anyone who undercuts you.`,
    });
  }
  if (best.daysToSell !== undefined) {
    reasons.push({
      code: 'time-to-sell',
      message: `Should sell in about ${Math.max(1, Math.round(best.daysToSell))} day(s).`,
    });
  } else {
    reasons.push({
      code: 'unknown-demand',
      severity: 'warning',
      message: "No record of how many get listed each day, so there's no telling how fast it sells.",
    });
  }
  if (volatility >= 0.2) {
    reasons.push({
      code: 'volatile',
      severity: 'warning',
      message: `Price swings about ±${pct(volatility)} from day to day.`,
    });
  }
  if ((listings.sellers ?? 0) >= CROWDED_SELLERS) {
    reasons.push({
      code: 'crowded',
      severity: 'warning',
      message: `${listings.sellers} other sellers: expect to be undercut.`,
    });
  }
  if (held > 0) {
    reasons.push({
      code: 'already-held',
      message: `You already have ${held} (bags, bank, mail or on the AH).`,
    });
  }
  if (depositEach === undefined) {
    reasons.push({
      code: 'no-vendor-price',
      severity: 'warning',
      message: 'Vendor price unknown, so deposits are not counted.',
    });
  }
  if (scanAgeHours > 2) {
    reasons.push({
      code: 'stale-scan',
      severity: 'warning',
      message: `Listings are ${Math.round(scanAgeHours)} hours old: check them, and never pay more than ${money(maxUnitPrice)} each.`,
    });
  }

  const kHistory = mv.fromListings ? 0.4 : clamp((mv.stats?.days ?? 0) / 7, 0.3, 1);
  const kVol = clamp(1 - volatility / 0.5, 0.2, 1);
  const kFresh = clamp(1 - (scanAgeHours / p.maxScanAgeHours) * 0.5, 0.5, 1);
  const kDemand = best.daysToSell === undefined ? 0.6 : clamp(2 / Math.max(best.daysToSell, 0.5), 0.3, 1);
  const kCrowd = (listings.sellers ?? 0) >= CROWDED_SELLERS ? 0.8 : 1;
  const confidence = clamp(kHistory * kVol * kFresh * kDemand * kCrowd, 0.05, 1);

  const details: Detail[] = [
    { label: 'Market value', value: mv.value, format: 'copper' },
    { label: 'Relist price', value: best.relistAt, format: 'copper' },
    { label: 'Pay at most', value: maxUnitPrice, format: 'copper' },
    { label: 'Cost', value: best.cost, format: 'copper' },
    { label: 'Headroom', value: best.reserve, format: 'copper' },
    { label: 'AH cut', value: best.ahCut, format: 'copper' },
    { label: 'Lost deposits', value: best.deposit, format: 'copper' },
    { label: 'Return', value: best.returnRate * 100, format: 'percent' },
    { label: 'Price swing', value: volatility * 100, format: 'percent' },
    { label: 'Days of history', value: mv.stats?.days ?? 0, format: 'number' },
    { label: 'Listed now', value: listings.quantity, format: 'number' },
  ];
  if (mv.stats?.typicalAvailable !== undefined) {
    details.push({ label: 'Usually listed', value: mv.stats.typicalAvailable, format: 'number' });
  }
  if (best.daysToSell !== undefined)
    details.push({ label: 'Days to sell', value: best.daysToSell, format: 'days' });
  if (listings.sellers !== undefined)
    details.push({ label: 'Other sellers', value: listings.sellers, format: 'number' });

  return {
    itemKey,
    action: 'buy',
    buy: { quantity: best.quantity, maxUnitPrice, cost: best.cost, levels: bought },
    sell: { to: 'auction', unitPrice: best.relistAt, duration },
    expected: {
      revenue: best.revenue,
      ahCut: best.ahCut,
      deposit: best.deposit,
      cost: best.cost,
      profit: best.profit,
    },
    reserve: best.reserve,
    confidence,
    score: Math.round(best.profit * confidence),
    reasons,
    details,
  };
}

export const flipping: RecommendationStrategy<typeof flippingParams> = {
  id: 'flipping',
  name: 'Flipping',
  description:
    "Buy listings that are cheaper than the item usually sells for, and relist them at its usual price. Uses your latest Auctionator Full Scan (every listing) and Auctionator's daily price history. For each item it works out how many of the cheapest listings to buy out, and where to relist, for the most profit. It keeps within your gold, with a reserve and headroom to buy out anyone who undercuts you.",
  version: 1,
  params: flippingParams,
  requires: ['market.listings', 'character.money'],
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
    const scanAgeHours = Math.max(0, (input.now - scan.scannedAt) / HOUR);
    if (scanAgeHours > p.maxScanAgeHours) {
      notes.push({
        code: 'stale-scan',
        severity: 'warning',
        message: `The latest Full Scan is ${Math.round(scanAgeHours)} hours old, more than the ${p.maxScanAgeHours} hours allowed. Run a new one, or raise the limit.`,
      });
      return { recommendations: [], notes };
    }

    const gold = input.character.money;
    const skipped: Record<string, number> = {};
    const recs: Recommendation[] = [];
    for (const [itemKey, listings] of Object.entries(scan.items)) {
      const r = recommendItem(input, itemKey, listings, input.items[itemKey], p, scanAgeHours, gold, skipped);
      if (r) recs.push(r);
    }
    recs.sort((a, b) => b.score - a.score || a.itemKey.localeCompare(b.itemKey));

    // Budget: best-scored first, each needing its cost plus headroom.
    let planned = 0;
    const spendable = gold !== undefined ? Math.floor((gold * (100 - p.reservePercent)) / 100) : undefined;
    if (spendable !== undefined) {
      for (const r of recs) {
        const need = r.buy!.cost + (r.reserve ?? 0);
        if (planned + need <= spendable) {
          r.withinBudget = true;
          planned += need;
        } else {
          r.withinBudget = false;
          r.reasons.push({
            code: 'over-budget',
            severity: 'warning',
            message: 'Not in the plan: better flips use up the budget first.',
          });
        }
      }
      // Within-budget first, keeping score order inside each group.
      recs.sort((a, b) => Number(b.withinBudget) - Number(a.withinBudget));
    } else {
      notes.push({
        code: 'no-gold',
        severity: 'warning',
        message: "This character's gold isn't known, so there's no budget: every flip is listed.",
      });
    }

    const checked = Object.keys(scan.items).length;
    const why = Object.entries(skipped)
      .sort((a, b) => b[1] - a[1])
      .map(([k, n]) => `${n} ${k}`)
      .join(', ');
    notes.push({
      code: 'summary',
      message: `Checked ${checked} items from a scan ${scanAgeHours < 1 ? 'under an hour' : `${Math.round(scanAgeHours)} hours`} old: ${recs.length} worth flipping${why ? `; skipped ${why}` : ''}.`,
    });
    return {
      recommendations: recs,
      notes,
      budget: { gold, spendable, planned },
    };
  },
};
