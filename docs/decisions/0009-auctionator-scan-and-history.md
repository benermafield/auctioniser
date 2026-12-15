# ADR-0009: Read Auctionator's Full Scan and price history (beyond API v1)

- **Status:** Accepted
- **Date:** 2026-12-15
- **Amends:** [ADR-0007](0007-auctionator-price-source.md), which allowed only `Auctionator.API.v1`

## Context

The first real strategy, flipping, needs two things Auctionator's public API doesn't give:

1. **Every current listing** of an item (unit price and quantity), to work out what it costs to buy up to a price. API v1 only gives the lowest price.
2. **Several days of prices**, to know what an item usually sells for and how much it swings. API v1 only gives the latest lowest price and its age.

Auctionator has both. Other open-source WoW: Forever addons already rely on them (December 2026):
- [AH Tracker](https://github.com/JordanRheeder/ah-tracker) registers for `Auctionator.FullScan.Events.ScanComplete` on `Auctionator.EventBus`. The event carries every auction from the scan (`GetReplicateItemInfo` results).
- [CaerdonWardrobe](https://github.com/Caerdon/CaerdonWardrobe) reads `Auctionator.Database:GetPriceHistory(dbKey)` after `Auctionator.Utilities.DBKeyFromLink`. That gives the daily lowest price (`minSeen`) and quantity listed (`available`) by day number (`rawDay`, counted from `Auctionator.Constants.SCAN_DAY_0`).

## Decision

- The addon listens to Auctionator's **Full Scan complete** event. It summarises each item's listings into a price ladder (unit price → quantity, auctions), cheapest first, capped at 30 levels. It leaves out the player's own characters' auctions and bid-only auctions, and counts distinct other sellers. It stores no seller names.
- After a scan, and for held items at each refresh, it reads up to 21 days of **price history** from `Auctionator.Database:GetPriceHistory`.
- It still **never acts on the auction house itself** (no queries, no purchases). It only reads what Auctionator already gathered.
- These are Auctionator internals, not a promised API. Every access is type-checked and `pcall`'d. If any of it is missing, the export simply lacks listings or history, and strategies explain what's missing.
- Export format: additive optional fields (`listings`, `history`, `scanDay0`), so `schemaVersion` stays 1. See [export-format.md](../export-format.md).
- The neutral auction house (goblin towns, 15% cut) gets its own key, `<realm>-Neutral`, detected from the zone name when the AH opens.

> **Note (2026-12-15, found in game):** on the modern auction house, Auctionator has two Full Scan modes. Its Full Scan button runs the **summary** scan unless its `REPLICATE_SCAN` option is on (Options, Advanced: "Use alternate slower scan mode by default"), and that option is off by default. Only the **replicate** scan fires `FullScan.Events.ScanComplete` with every auction. The summary scan fires `IncrementalScan.Events.ScanComplete` with each item's lowest price and total quantity only, which is not enough for flipping. The addon listens for both. After a summary scan it explains this in chat, and `/aucz replicate` turns the option on when the player asks. See [addon.md](../addon.md#auctionator-integration).

## Alternatives considered

- **Our own AH scanning** (`C_AuctionHouse.ReplicateItems`): duplicates Auctionator's work, adds load on the AH and server throttling, and is more code to keep working. Users already run Auctionator scans.
- **Capture search results only** (the items the player looks at): no full picture of the market. Flipping needs every item to find opportunities.
- **Read Auctionator's SavedVariables file on the site:** breaks ADR-0003's "one file, our format" contract, and Auctionator's file doesn't keep individual listings anyway.

## Consequences

- An Auctionator update could rename these internals. The addon degrades quietly, and the in-game checklist covers it.
- Export files get bigger: roughly one line per item on the AH plus a history string. That's fine for SavedVariables (a few MB at most).
- Strategies can now judge "usual price", volatility and listing volume, not just the latest lowest price.
