# Strategy: `vendor-flip`

Buy listings priced below what a vendor pays for the item, and sell them to a vendor. No AH cut, no deposit, no waiting, no risk except the listing being gone.

## Data it needs

- **Auctionator Full Scan** (`market.listings`).
- **Vendor prices** (`items[*].vendorPrice`). Scanned items the client hadn't loaded may lack one: they're counted in the notes and skipped.

## How it works

For each scanned item with a vendor price: buy every price level at least _minimum margin_ below the vendor price. Profit = units × vendor price − cost. It must clear the _minimum profit_. Score = profit × freshness. Within the character's gold, best first.

## Settings

| Setting                    | Default                         |
| -------------------------- | ------------------------------- |
| Minimum profit per item    | 1s                              |
| Minimum margin per listing | 5% under the vendor price       |
| Ignore scans older than    | 6 hours (these get bought fast) |

## Known weaknesses

- Such listings are rare and short-lived. By the time the file is uploaded they've often gone. In-game tools (e.g. a sniper addon) are better at this; this strategy is mostly a second example of a pluggable strategy.

## In game

Ported to Lua in `addon/Auctioniser/Recommend/Strategies/` and kept in step by the parity tests ([recommendation-engine.md](../../../../../../docs/recommendation-engine.md#in-game-port-and-parity)). Change both together.
