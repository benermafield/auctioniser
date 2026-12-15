# ADR-0003: Export via SavedVariables, as native Lua tables

- **Status:** Proposed
- **Date:** 2026-12-15

## Context

WoW addons can't write arbitrary files or make network requests. The only persistence is SavedVariables: Lua tables the client writes to `WTF/Account/<ACCOUNT>/SavedVariables/<Addon>.lua` on logout or `/reload`.

## Decision

The addon stores its export in an account-wide SavedVariable `AuctioniserDB` as **native Lua tables** (structure in `docs/export-format.md`). The user uploads that file. The site contains a small parser for the Lua table-literal subset the client writes. It never executes the file.

## Alternatives considered

- **Encode a JSON (or compressed/base64) string inside SavedVariables:** the site would still have to unescape a Lua string, the file isn't human-readable, and the addon needs an encoder. Smaller files, though. We can revisit if size becomes a problem.
- **Copy/paste export string from an in-game dialog:** avoids finding the file, but large strings in edit boxes are slow and clunky. Kept as a possible *additional* path later.
- **Have the site read the price addon's own SavedVariables directly (Auctioneer at the time, now Auctionator):** couples us to its internal storage format, and makes the user upload several files. Rejected: we call Auctioneer's API from our addon instead.

## Consequences

- Readable, debuggable exports. Fixtures are easy to hand-write.
- We maintain a Lua-literal parser (small, well-tested).
- The account-wide file naturally holds several characters.
- Users must `/reload` or log out before uploading. Both the addon and the site must say so.
