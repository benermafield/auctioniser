# Open questions

When one is answered, move it to **Resolved** with the answer and a link to where it's now documented (doc or ADR).

Priority: **H** = blocks the next phase. **M** = needed soon. **L** = can wait.

## Open

### Game and addon platform
| # | Pri | Question | Notes |
|---|---|---|---|
| Q1 | H | What are the Forever client's interface version and addon API surface (container, item, AH APIs)? | Community guides say Forever uses the modern API and its own `_forever_` folder. Verify in client. |
| Q2 | H | What API does **Auctioneer (Forever)** expose for market value, per-stat values and current scan data? Does it still answer at `PLAYER_LOGOUT`? | Biggest addon-side unknown. See [addon.md](addon.md#auctioneer-integration). |
| Q3 | M | How do Auctioneer and the Forever AH identify items: item ID, ID + suffix, something else? | Decides the `itemKey` rule in [export-format.md](export-format.md#item-identity). |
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
| Q12 | L | Licence for the repo (site + addon)? | Needed before publishing the addon publicly. We don't bundle Auctioneer, so its licence doesn't constrain ours. |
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
| R8 | Store data locally? | Yes: keep every uploaded file, with a Local data page to view, download, export and clear | [ADR-0006](decisions/0006-local-data-library.md) |
