# Fixtures

Sample export files: the contract between the addon and the site ([docs/export-format.md](../docs/export-format.md)).

| File | Purpose |
|---|---|
| `export-v1-basic.lua` | One account, two characters on one realm (main + bank alt), bags/bank/mail/auctions, Auctionator prices (one flagged as not exact) with daily history, and an Auctionator Full Scan (price ladders for held and unheld items) shaped so flipping finds some flips and skips others. Includes a soulbound item and a random-suffix item. |
| `export-v1-addon-sim.lua` | **Generated**: what the real addon writes when run in the simulated client (`addon/tests/run.lua`). Don't edit by hand. Regenerate with `lua5.1 addon/tests/run.lua --update`. |
| `export-v1-flipping-edges.lua` | Edge cases for the strategies: a neutral AH with a scan and a faction AH without one, a truncated ladder, volatile prices, short history, items held by alts and on auction, a missing vendor price, a character on the other faction whose items must not count. |
| `strategy-parity.lua` | **Generated**: the TypeScript strategies' results on the parity cases, which the Lua strategies must match. Don't edit by hand. Regenerate with `npm run parity:update` in `web/`. |
| `export-v1-second-account.lua` | A second account: an **older** copy of a character from the basic file (must lose when merged) plus a character on another realm/faction with its own prices. |

Rules:
- Hand-written fixtures use the same layout the WoW client writes (`["key"] = value,` and `-- [n]` comments on array entries).
- Each `schemaVersion` keeps at least one fixture forever, for migration tests.
- Real exports may be added once anonymised (rename characters and realms).
