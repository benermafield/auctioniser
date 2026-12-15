/**
 * Auction house rules and fee maths, in one place (docs/recommendation-engine.md#rules-for-strategies).
 *
 * The numbers are for WoW: Forever and are NOT yet confirmed in game (open question Q4):
 *  - AH cut: 5% at faction auction houses, 15% at the neutral (goblin towns) one.
 *  - Durations 2h / 8h / 24h, with a deposit of 5% / 20% / 60% of the vendor price per unit.
 *    The deposit comes back when the item sells and is lost when it expires.
 */
import type { Copper, ServerKey } from '../model/types';
import { isNeutralServerKey } from '../model/types';

export const AH_CUT = { faction: 0.05, neutral: 0.15 } as const;

export const AUCTION_DURATIONS = ['2h', '8h', '24h'] as const;
export type AuctionDuration = (typeof AUCTION_DURATIONS)[number];

export const DEPOSIT_RATE: Record<AuctionDuration, number> = { '2h': 0.05, '8h': 0.2, '24h': 0.6 };

export function ahCutRate(serverKey: ServerKey): number {
  return isNeutralServerKey(serverKey) ? AH_CUT.neutral : AH_CUT.faction;
}

/** Deposit for posting one unit, or undefined when the vendor price is unknown. */
export function depositPerUnit(
  vendorPrice: Copper | undefined,
  duration: AuctionDuration,
): Copper | undefined {
  if (vendorPrice === undefined) return undefined;
  return Math.floor(vendorPrice * DEPOSIT_RATE[duration]);
}

/** What selling `quantity` at `unitPrice` brings in, and what the AH keeps. */
export function saleProceeds(unitPrice: Copper, quantity: number, cutRate: number) {
  const revenue = unitPrice * quantity;
  const ahCut = Math.round(revenue * cutRate);
  return { revenue, ahCut, net: revenue - ahCut };
}
