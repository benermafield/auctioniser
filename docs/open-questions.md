# Open questions

When one is answered, move it to **Resolved** with the answer and a link to where it's now documented (doc or ADR).

Priority: **H** = blocks the next phase. **M** = needed soon. **L** = can wait.

## Open

### Game and addon platform
| # | Pri | Question | Notes |
|---|---|---|---|
| Q1 | H | Which **Auction House API** does Forever use for own auctions: modern `C_AuctionHouse` or the classic owner list? Are the bank-tab bag IDs right? | Other Forever addons use modern `C_AuctionHouse` (commodities, `ReplicateItems`), so probably modern. The addon supports both. Needs the [in-game checklist](addon.md#in-game-test-checklist). |
| Q2 | M | Does Auctionator's API answer during `PLAYER_LOGOUT`? | Price history is now read from Auctionator's database, and listings from its Full Scan event ([ADR-0009](decisions/0009-auctionator-scan-and-history.md)). Both still need confirming in game. |
| Q3 | M | Does Auctionator price random-suffix items separately when given a full link? | itemKey keeps suffixes apart, the addon queries with links, and fallbacks are flagged `exact = false`. Confirm in game. |
| Q4 | H | What are the AH rules in Forever: deposit formula, AH cut %, durations, faction vs neutral AH? | `core/pricing` assumes: cut 5% (faction) / 15% (neutral); durations 2h / 8h / 24h; deposit 5% / 20% / 60% of the vendor price. From guides and other addons, **not verified**. Flipping profits depend on them. |

| Q15 | M | Does Forever mark random suffixes ("of the Bear") with the classic suffix field (link field 7) or with **bonus IDs**? | One Forever addon (CaerdonWardrobe) says bonus IDs. If so, our itemKey merges all variants of an item: prices and flips for random-suffix gear would be wrong. Check a link in game. |
| Q19 | H | Does buying work as the addon expects on Forever: `C_AuctionHouse.SendSearchQuery`, commodity search results, `StartCommoditiesPurchase` → `COMMODITY_PRICE_UPDATED` → `ConfirmCommoditiesPurchase`, and `PlaceBid` with `AUCTION_HOUSE_PURCHASE_COMPLETED`? Which goods are commodities? | Copied from another Forever addon that buys (AuctionatorSniperBuyout) and tested in the simulated client only ([ADR-0010](decisions/0010-in-game-recommendations.md)). Random-suffix gear is searched by item ID and matched by link: it may not be found. |
| Q20 | M | Do the panel's frames look and behave right in the Forever client (templates, slider, multi-line paste box, Escape to close)? | Only basic templates are used, but layout isn't simulated. In-game checklist. |
| Q16 | L | Neutral AH detection uses English zone names. Which zone names does a non-English client report? | Elsewhere the faction AH is assumed. |

### Product
| # | Pri | Question | Notes |
|---|---|---|---|
| Q5 | M | Which locations matter for v1: bags only, or bags + bank + mail? | Current plan: all three, each with a freshness timestamp. |
| Q6 | M | Which actions should recommendations cover in v1: auction only, or also vendor / keep? | Current plan: auction / vendor / keep. |
| Q7 | L | Should the blacklist be per account or per character by default? | Current plan: account-wide default, per-character supported in data. |
| Q18 | M | Are flipping's defaults sensible (reserve 20%, 25% per item, 50% headroom, 1g / 15% minimum, 5 days to sell)? | Owner to review against real scans. See the [strategy README](../web/src/core/recommend/strategies/flipping/README.md). |
| Q9 | L | Is it OK to load item icons/tooltips from a third party (e.g. Wowhead)? | It's still client-side, but it sends requests to that third party. Default: no. |

### Engineering
| # | Pri | Question | Notes |
|---|---|---|---|
| Q12 | L | Licence for the repo (site + addon)? | Needed before publishing the addon publicly. We don't bundle Auctionator, so its licence doesn't constrain ours. |
| Q13 | L | Product/addon name: keep "Auctioniser"? | Assumed throughout the docs. |

### Strategy
| # | Pri | Question | Notes |
|---|---|---|---|
| Q14 | L | Which selling strategies (for what the player holds) come next? | Flipping came first. Candidates: market-value-based auction/vendor, undercut lowest ([recommendation-engine.md](recommendation-engine.md#strategies)). |

## Resolved

| # | Question | Answer | Where |
|---|---|---|---|
| R1 | Backend or client-only? | Client-only, static, GitHub Pages | [ADR-0001](decisions/0001-client-side-static-site.md) |
| R2 | Where does the addon live and how is it downloaded? | Same repo; CI zips it into the site | [ADR-0002](decisions/0002-monorepo-addon-and-site.md) |
| R3 | One recommendation algorithm or many? | Many, pluggable, user-selectable | [ADR-0004](decisions/0004-pluggable-recommendation-strategies.md) |
| R4 | Can GitHub Pages be used for this repo? | Yes: the repo is public. Pages source set to GitHub Actions | [web-app.md](web-app.md#build-and-deploy) |
| R5 (Q8) | Single character or all characters? | Store and merge all characters, across files. Recommend for the active character, using alts' holdings | [ADR-0006](decisions/0006-local-data-library.md) |
| R6 (Q10) | Mobile support? | No: desktop only | [web-app.md](web-app.md#constraints) |
| R7 (Q11) | UI framework? | React + TS + Vite, plain CSS, chosen for AI-assisted development; function over form | [ADR-0005](decisions/0005-web-stack.md) |
| R9 | Forever's addon platform | Interface 16001, `_forever_` folder, Lua 5.1, `C_Container`/`C_Item`, bank tabs; realm can be empty | [addon.md](addon.md#platform-facts-wow-forever) |
| R10 | Which price addon? | **Auctionator** (not Auctioneer) | [ADR-0007](decisions/0007-auctionator-price-source.md) |
| R12 (Q17) | May the addon read Auctionator's internals (Full Scan event, price history)? | Yes: accepted by the owner. Every access is checked, so a change in Auctionator means missing data, not errors | [ADR-0009](decisions/0009-auctionator-scan-and-history.md) |
| R11 | First real strategy? | **Flipping**: buy below market value, relist; with budget, reserve and headroom. Plus vendor flip | [recommendation-engine.md](recommendation-engine.md#strategies) |
| R14 | Which Auctionator scan gives every listing? | Only its **replicate** Full Scan, which is off by default (the button runs a summary scan otherwise). The addon says so after a summary scan, and `/aucz replicate` switches it | [addon.md](addon.md#auctionator-integration) |
| R13 | Recommendations in game too? | Yes, hybrid: a simple addon panel with buy buttons; the site stays the place for analysis and settings. Strategies exist in TS and Lua, kept in step by a shared parity fixture | [ADR-0010](decisions/0010-in-game-recommendations.md) |
| R8 | Store data locally? | Yes: keep every uploaded file, with a Local data page to view, download, export and clear | [ADR-0006](decisions/0006-local-data-library.md) |
