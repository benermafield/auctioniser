# Open questions

When one is answered, move it to **Resolved** with the answer and a link to where it's now documented (doc or ADR).

Priority: **H** = blocks the next phase. **M** = needed soon. **L** = can wait.

## Open

### Game and addon platform
| # | Pri | Question | Notes |
|---|---|---|---|
| Q1 | H | Which **Auction House API** does Forever use for own auctions: modern `C_AuctionHouse` or the classic owner list? Are the bank-tab bag IDs right? | Interface (16001), containers and items are now known ([addon.md](addon.md#platform-facts-wow-forever)). The addon supports both AH APIs. Needs the [in-game checklist](addon.md#in-game-test-checklist). |
| Q2 | M | Does Auctionator's API answer during `PLAYER_LOGOUT`? Does it expose price **history** (several days) as well as the latest price? | The latest price, its age and "exact" are collected ([ADR-0007](decisions/0007-auctionator-price-source.md)). History would help strategies judge a single cheap listing. |
| Q3 | M | Does Auctionator price random-suffix items separately when given a full link? | itemKey keeps suffixes apart, the addon queries with links, and fallbacks are flagged `exact = false`. Confirm in game. |
| Q4 | M | What are the AH rules in Forever: deposit formula, AH cut %, durations, faction vs neutral AH? | Needed for `core/pricing`. Keep them as named constants. |

### Product
| # | Pri | Question | Notes |
|---|---|---|---|
| Q5 | M | Which locations matter for v1: bags only, or bags + bank + mail? | Current plan: all three, each with a freshness timestamp. |
| Q6 | M | Which actions should recommendations cover in v1: auction only, or also vendor / keep? | Current plan: auction / vendor / keep. |
| Q7 | L | Should the blacklist be per account or per character by default? | Current plan: account-wide default, per-character supported in data. |
| Q9 | L | Is it OK to load item icons/tooltips from a third party (e.g. Wowhead)? | It's still client-side, but it sends requests to that third party. Default: no. |

### Engineering
| # | Pri | Question | Notes |
|---|---|---|---|
| Q12 | L | Licence for the repo (site + addon)? | Needed before publishing the addon publicly. We don't bundle Auctionator, so its licence doesn't constrain ours. |
| Q13 | L | Product/addon name: keep "Auctioniser"? | Assumed throughout the docs. |

### Strategy
| # | Pri | Question | Notes |
|---|---|---|---|
| Q14 | L | What should the "real" recommendation strategies be? | Deliberately deferred. The engine supports any number ([recommendation-engine.md](recommendation-engine.md)). |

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
| R8 | Store data locally? | Yes: keep every uploaded file, with a Local data page to view, download, export and clear | [ADR-0006](decisions/0006-local-data-library.md) |
