# Glossary

| Term | Meaning |
|---|---|
| **AH** | Auction House. |
| **Auctionator** | Existing third-party WoW addon that scans the AH and records the lowest buyout per item per day. Our addon reads its prices through `Auctionator.API.v1` ([ADR-0007](decisions/0007-auctionator-price-source.md)), and its Full Scan and price history through its internals ([ADR-0009](decisions/0009-auctionator-scan-and-history.md)). (Not to be confused with *Auctioneer*, a different addon.) |
| **AH price** | Auctionator's lowest buyout per unit for an item, the last time it saw it, with its age in days. |
| **Auctioniser** | This project: our addon plus our website. |
| **ADR** | Architecture Decision Record: a short doc in `docs/decisions/` recording a decision, its context and its consequences. |
| **Candidate** | An item that passed all filters and is given to a strategy. |
| **Collector** | An addon module that gathers one kind of data (bags, bank, …). |
| **Copper** | The smallest WoW currency unit. 100 copper = 1 silver, 100 silver = 1 gold. All money in code is integer copper. |
| **Dataset** | The merged model of all stored files: every character, newest data per character and location, with provenance. What filters and strategies work on. |
| **Deposit** | The fee paid when posting an auction, based on the vendor price and duration. Refunded when it sells, lost if it expires. |
| **Flipping** | Buying items on the AH to relist them at a higher price. A *snipe* buys a few cheap listings; a *reset* buys out every listing below a price to set a new, higher one. |
| **Full scan** | Auctionator's scan of every auction on the AH. When it finishes, our addon stores each item's price ladder. |
| **Headroom** | Gold a flip keeps aside, beyond its cost, to buy out new cheap listings that undercut you before yours sell. |
| **Excluded item** | An item removed by a filter (blacklisted, soulbound, …), kept with its reason for display. |
| **Export / export file** | The `Auctioniser.lua` SavedVariables file the addon writes and the user uploads. Specified in [export-format.md](export-format.md). |
| **Filter** | A pipeline stage that turns items into candidates or excluded items. The blacklist is a filter. |
| **Fixture** | A sample export file in `fixtures/`, used for tests and as the addon↔site contract. |
| **Import record** | One uploaded file as stored in the browser: original text plus summary metadata. See [web-app.md](web-app.md#local-data-import-library). |
| **itemKey** | Our stable item identifier: `"<itemID>"` or `"<itemID>:<suffixID>"`. |
| **Market value** | What an item usually sells for. In flipping: the recency-weighted median of Auctionator's daily lowest prices, outlier days removed. |
| **Neutral AH** | The goblin towns' shared auction house (Booty Bay, Gadgetzan, Everlook): 15% cut. Its data is keyed `<realm>-Neutral`. |
| **Price history** | Auctionator's daily record of an item's lowest price and how many were listed. |
| **Price ladder** | An item's listings grouped by unit price, cheapest first, with quantity and number of auctions at each price. |
| **SavedVariables** | WoW's only addon persistence: Lua tables written to `WTF/…/SavedVariables/*.lua` on logout or `/reload`. |
| **Snapshot** | The site's normalised, version-independent model of one export file. Several Snapshots merge into a Dataset. |
| **Source** | An addon module that pulls market data from another addon (e.g. Auctionator). |
| **Strategy** | A pluggable recommendation algorithm. See [recommendation-engine.md](recommendation-engine.md). |
| **WoW: Forever** | *World of Warcraft: Forever*, the game version this project targets. |
