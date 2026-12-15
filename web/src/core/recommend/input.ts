/** Building a StrategyInput from the merged dataset. */
import type { Dataset } from '../merge/merge';
import {
  marketId,
  neutralServerKey,
  serverKeyFor,
  STACK_LOCATIONS,
  type CharacterKey,
  type ItemKey,
  type ServerKey,
  type UnixSeconds,
} from '../model/types';
import { ahCutRate } from '../pricing/auctionHouse';
import type { Holding, MarketView, StrategyInput } from './types';

const SOURCE = 'auctionator';

/** The auction houses a character can use that we have market data for: its faction's, then the neutral one. */
export function auctionHousesFor(dataset: Dataset, characterKey: CharacterKey): ServerKey[] {
  const c = dataset.characters.find((x) => x.key === characterKey);
  if (!c) return [];
  return [serverKeyFor(c), neutralServerKey(c)].filter(
    (k) => dataset.markets[marketId({ source: SOURCE, serverKey: k })],
  );
}

export function marketView(dataset: Dataset, serverKey: ServerKey): MarketView {
  const m = dataset.markets[marketId({ source: SOURCE, serverKey })];
  return {
    serverKey,
    cutRate: ahCutRate(serverKey),
    prices: m?.prices ?? {},
    collectedAt: m?.collectedAt,
    listings: m?.listings,
  };
}

/** What every character on the same realm and faction holds, per item (the neutral AH is reachable by all of them). */
export function holdingsFor(dataset: Dataset, characterKey: CharacterKey): Map<ItemKey, Holding[]> {
  const me = dataset.characters.find((x) => x.key === characterKey);
  const out = new Map<ItemKey, Holding[]>();
  if (!me) return out;
  const add = (itemKey: ItemKey, h: Holding) => {
    const list = out.get(itemKey);
    const same = list?.find((x) => x.character === h.character && x.location === h.location);
    if (same) same.count += h.count;
    else if (list) list.push(h);
    else out.set(itemKey, [h]);
  };
  for (const c of dataset.characters) {
    if (serverKeyFor(c) !== serverKeyFor(me)) continue;
    for (const loc of STACK_LOCATIONS) {
      const data = c.locations[loc];
      for (const s of data?.items ?? []) {
        if (!s.bound)
          add(s.itemKey, { character: c.key, location: loc, count: s.count, updatedAt: data!.updatedAt });
      }
    }
    for (const a of c.auctions?.items ?? []) {
      add(a.itemKey, {
        character: c.key,
        location: 'auctions',
        count: a.count,
        updatedAt: c.auctions!.updatedAt,
      });
    }
  }
  return out;
}

export function buildStrategyInput(
  dataset: Dataset,
  characterKey: CharacterKey,
  now: UnixSeconds,
  serverKey?: ServerKey,
): StrategyInput | undefined {
  const character = dataset.characters.find((x) => x.key === characterKey);
  if (!character) return undefined;
  return {
    dataset,
    character,
    market: marketView(dataset, serverKey ?? serverKeyFor(character)),
    items: dataset.items,
    holdings: holdingsFor(dataset, characterKey),
    now,
  };
}

/** Total units held across characters and locations. */
export function heldCount(holdings: readonly Holding[] | undefined): number {
  return (holdings ?? []).reduce((n, h) => n + h.count, 0);
}
