# ADR-0007: Auctionator is the price source (replacing Auctioneer)

- **Status:** Accepted. Amended by [ADR-0009](0009-auctionator-scan-and-history.md): the addon also reads Auctionator's Full Scan event and price history
- **Date:** 2026-12-15

## Context

The project started out assuming the player uses **Auctioneer** for Auction House data, and addon 0.1.0 read `AucAdvanced.API.GetMarketValue`. The owner clarified that the addon they use is **Auctionator**, a different addon.

The two give different kinds of price:
- **Auctioneer:** a statistical "market value" (a long-run median) plus how often the item was seen.
- **Auctionator:** the **lowest buyout** the last time it saw the item, how old that price is in days, and whether the price is for this exact variant.

## Decision

- The addon reads prices only from Auctionator's public API (`Auctionator.API.v1`): `GetAuctionPriceByItemLink`/`…ByItemID`, `GetAuctionAgeBy…` and `IsAuctionDataExactBy…`. It passes the string caller ID `"Auctioniser"`, links where available, and numeric item IDs otherwise.
- The export stores them under `market.auctionator[<realm>-<faction>].prices[itemKey] = { minBuyout, ageDays, exact? }`.
- Auctioneer support is removed entirely, not kept alongside. The site ignores `market.auctioneer` with a warning. Addon 0.2.0 deletes it from the saved file.
- No `schemaVersion` bump: 0.1.0 was public for under a day, and the owner doesn't use Auctioneer, so no real files with Auctioneer data were expected (see the history note in `docs/export-format.md`).

## Alternatives considered

- **Support both Auctioneer and Auctionator:** more code and tests for an addon the owner doesn't use. The source structure (`Sources/<id>.lua`, `market.<id>`, `MARKET_SOURCES`) still makes it easy to add another source later.
- **Bump `schemaVersion` with a migration:** the correct process once real files exist. Not worth it for data that was never produced in the wild.

## Consequences

- Prices are a **snapshot of the lowest listing**, not an average. Recommendation strategies must allow for stale prices (use `ageDays`) and for one-off cheap listings.
- Price freshness depends on the player running Auctionator scans. The addon and site remind them.
- Strategy ideas in `docs/recommendation-engine.md` are phrased in terms of Auctionator's price.
