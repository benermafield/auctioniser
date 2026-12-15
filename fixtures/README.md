# Fixtures

Sample export files: the contract between the addon and the site ([docs/export-format.md](../docs/export-format.md)).

| File | Purpose |
|---|---|
| `export-v1-basic.lua` | One account, two characters on one realm (main + bank alt), bags/bank/mail/auctions, Auctioneer prices. Includes a soulbound item and a random-suffix item. |
| `export-v1-second-account.lua` | A second account: an **older** copy of a character from the basic file (must lose when merged) plus a character on another realm/faction with its own market data. |

Rules:
- Hand-written fixtures use the same layout the WoW client writes (`["key"] = value,` and `-- [n]` comments on array entries).
- Each `schemaVersion` keeps at least one fixture forever, for migration tests.
- Real exports may be added once anonymised (rename characters and realms).
