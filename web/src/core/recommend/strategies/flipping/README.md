# Strategy: `flipping`

Buy listings that are cheaper than the item usually sells for, and relist them at (up to) its usual price. "Buy low, sell normal", plus market resets when buying several price levels pays more.

## Data it needs

- **Auctionator Full Scan** (`market.listings`): every buyable listing as a price ladder. Without it the strategy only explains how to get one.
- **Auctionator price history** (daily lowest price and quantity listed). Without enough of it, the market value is guessed from the listings, at low confidence.
- **The character's gold**, for the budget. Without it, every flip is listed with a warning.
- Vendor price, for deposits. Missing for some scanned items: deposits are then left out, with a warning.

## How it works

For each item in the scan:

1. **Market value (M)** comes from `historyStats()`: a recency-weighted median of the daily lowest prices over the lookback window (14 days, the last 3 count double). Outlier days are dropped first (Hampel filter: more than 3 scaled MADs from the median, with the spread floored at 10%). With fewer than _Days of history needed_, M is the quantity-weighted median of the current listings instead, with a warning and low confidence. This is the closest we can get to TSM's DBMarket from Auctionator's data. Auctionator records the _lowest_ price each day, so M is on the low side, which is the cautious side.
2. **Skip** items whose price swings more than the limit: volatility is the scaled MAD of the daily lows ÷ M.
3. **Price cap:** relist at most at M × _Relist at most at_ (100% by default).
4. **Every way to flip:** buy the cheapest _k_ price levels and relist 1c under level _k+1_ (or at the cap, if that's lower). For each _k_:
   - `profit = quantity × relist × (1 − AH cut) − quantity × deposit × expected expiries − cost`
   - It must clear the _minimum profit_ and _minimum return_ (profit ÷ cost).
   - **Time to sell:** `(quantity + what you already hold) ÷ demand`. Demand is half the average day-to-day change in quantity listed. That change is an upper bound on sales, because listings also expire and get cancelled. It must be under the _longest expected time to sell_. Without listing-volume history there's no limit, only a warning and lower confidence.
   - **Fits per item:** `cost + headroom ≤ gold × most to put into one item`, where headroom = cost × _headroom to defend a flip_.
   - The candidate with the **most profit** wins. So a small snipe is chosen when a bigger reset doesn't pay or doesn't fit the gold.
5. **Confidence** multiplies: history depth (days ÷ 7), price stability, scan freshness, time to sell, and a penalty for crowded markets (8+ other sellers). **Score** = profit × confidence.
6. **Budget:** best score first. Each flip needs its cost plus headroom, and flips are added until gold × (100% − _keep in reserve_) is used. The rest are shown as "over budget".

AH rules (5% cut, or 15% at the neutral AH; deposits of 5% / 20% / 60% of vendor price for 2h / 8h / 24h) come from `core/pricing` and are **not yet confirmed in game** (open question Q4).

## Settings (defaults)

| Setting                          | Default                | Why                                                                                           |
| -------------------------------- | ---------------------- | --------------------------------------------------------------------------------------------- |
| Keep in reserve                  | 20% of gold            | Never planned for: a safety margin                                                            |
| Most to put into one item        | 25% of gold            | Guides suggest 10–25% per item, to spread risk                                                |
| Headroom to defend a flip        | 50% of the item's cost | To buy out undercutters while you wait to sell. No source gives a number; this is a judgement |
| Minimum profit per item          | 1g                     | Not worth the clicks below that                                                               |
| Minimum return                   | 15%                    | Common rule of thumb: buy at ≤ 80–85% of market value                                         |
| Relist at most at                | 100% of market value   | Above that is speculation                                                                     |
| Price history to use / needed    | 14 days / 4 days       | Like TSM's 14-day market value                                                                |
| Skip items that swing more than  | 40%                    | Daily lows are noisy, so the limit is generous                                                |
| Longest expected time to sell    | 5 days                 | Gold tied up longer than that is a bad flip                                                   |
| Relist duration                  | 8h                     | Middle option: a moderate deposit                                                             |
| Expected expiries before selling | 1                      | You post each unit about twice                                                                |
| Ignore scans older than          | 24 hours               | Listings change fast                                                                          |

## Known weaknesses

- **No sales data.** Demand is guessed from listing-volume changes, and is often unknown.
- **Market value from daily lows** is noisier than a true market average, and a market that's been cheap all fortnight looks normal.
- **Competition** is only a seller count. Who undercuts, and how fast, is unknown.
- **The scan ages.** Recommendations give a maximum price per unit, which stays a safe rule after listings change, but the cheap ones may be gone.
- Ladders are capped at 30 price levels: a flip never plans beyond the levels it can see.
- Random-suffix gear may share one itemKey on Forever (open question Q15): avoid flipping gear until that's settled.

## Sources

Research summary (December 2026), mostly rules of thumb from gold-making guides:

- [TSM price sources](https://support.tradeskillmaster.com/en_US/custom-strings/which-price-sources-can-i-use-and-what-do-they-mean) and the [AuctionDB market value](https://support.tradeskillmaster.com/en_US/tsm-addon-documentation/auctiondb-market-value): a 14-day weighted average favouring the last 3 days, with outliers removed.
- [The Lazy Goldmaker: material flipping in Classic](https://thelazygoldmaker.com/material-flipping-is-still-the-king-of-entry-level-goldmaking-in-classic): buy at ≤ 80% of market value, sell at about 100%.
- [The Lazy Goldmaker: resetting markets](https://thelazygoldmaker.com/advanced-gold-making-tactics-resetting-markets) and [Cold's Gold Factory: tips for resetting](http://coldsgoldfactory.blogspot.com/2011/03/tips-for-resetting-market.html): resets need capital and suit low-competition, slower markets. Defending them needs gold to keep buying undercuts.
- [Deposit fee](https://warcraft.wiki.gg/wiki/Deposit_fee): based on vendor price; refunded on sale, lost on expiry.

## In game

Ported to Lua in `addon/Auctioniser/Recommend/Strategies/` and kept in step by the parity tests ([recommendation-engine.md](../../../../../../docs/recommendation-engine.md#in-game-port-and-parity)). Change both together.
