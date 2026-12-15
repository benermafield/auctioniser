# Export format specification

> Status: **schemaVersion 1, written by addon v0.1.0** (not yet confirmed against the real game). Field names and structure may still change until the first addon release. After that, changes need a version bump and a migration.

This is the contract between the addon (writer) and the website (reader). Sample files that conform to it live in `fixtures/` and are used by the site's tests.

## Transport: SavedVariables

WoW addons can't write arbitrary files. The only way to persist data is **SavedVariables**: global Lua tables that the game serialises to disk on logout, `/reload`, or exit. See [ADR-0003](decisions/0003-export-via-savedvariables.md).

- **File:** `<WoW install>/_forever_/WTF/Account/<ACCOUNT>/SavedVariables/Auctioniser.lua` (Forever has its own `_forever_` folder, separate from Retail and Classic)
- **Declared in the TOC as** `## SavedVariables: AuctioniserDB` (account-wide, so several characters can share one file)
- **Contents:** a Lua assignment, `AuctioniserDB = { ... }`, with nested tables, strings, numbers, booleans.

The site parses that subset of Lua (table constructors with `["key"] =` / `[1] =` / positional entries, strings with Lua escapes, numbers, booleans, `nil`, comments). It never executes it.

## Design rules

1. **Top-level envelope fields never change meaning:** `schemaVersion`, `addonVersion`, `exportedAt`. The site reads these first to pick a migration path.
2. **Additive first.** New optional fields can be added without bumping `schemaVersion`, as long as older readers can ignore them. Renaming, removing or changing the meaning of a field requires a bump plus a migration.
3. **Money in copper, time in Unix seconds, integers where possible.**
4. **Raw facts, not conclusions.** The addon exports what it observes (prices, counts, flags). Interpreting them is the site's job, so improving recommendations never needs a new addon release.
5. **Keyed by stable IDs**, not by localised names. Names are included for display only.
6. **Missing data is absent, not zero.** No market data means no `market` entry, not a price of `0`.

## Item identity

```
itemKey = "<itemID>"                       -- most items
itemKey = "<itemID>:<suffixID>"            -- random-suffix items ("of the Eagle" etc.)
```

The addon derives `itemKey` from the item link (item string). Other link parts (enchant, gems, unique ID) are dropped, because the AH and Auctioneer treat those copies as the same item. If Auctioneer keys items differently in Forever, this rule is revisited (see open questions).

## Structure (schemaVersion 1, draft)

```lua
AuctioniserDB = {
  schemaVersion = 1,
  addonVersion  = "0.1.0",
  exportedAt    = 1765800000,          -- time() of the most recent export update

  client = {
    interfaceVersion = 16001,          -- from GetBuildInfo() (Forever 1.60.1)
    build            = "…",
    locale           = "enGB",
  },

  -- One entry per character that has run the addon on this account.
  characters = {
    ["Name-Realm"] = {
      name = "Name", realm = "Realm", faction = "Alliance", class = "MAGE", level = 60,
      money = 1234567,                 -- copper
      updatedAt = 1765800000,

      -- Where each item is. Each location has its own snapshot time, because some
      -- (bank, mail) can only be read while that UI is open.
      locations = {
        bags = { updatedAt = 1765800000, items = {
          { itemKey = "2589", count = 20, bound = false },
          { itemKey = "15215:1027", count = 1, bound = false },
          -- one entry per stack/slot, not aggregated: stack sizes matter for posting
        }},
        bank = { updatedAt = 1765700000, items = { … } },   -- absent if never opened
        mail = { updatedAt = 1765600000, items = { … } },   -- absent if never opened
      },

      -- The player's current auctions, if the AH was opened this session.
      auctions = { updatedAt = 1765800000, items = {
        { itemKey = "2589", count = 20, buyout = 4000, bid = 3500, timeLeft = 3 },
      }},
    },
  },

  -- Static item information, once per itemKey (shared across characters).
  items = {
    ["2589"] = {
      name = "Linen Cloth", quality = 1, itemLevel = 5, requiredLevel = 0,
      classID = 7, subclassID = 5, maxStack = 20, vendorPrice = 13,  -- copper, per unit
      bindType = 0, icon = 132889,
      link = "|cffffffff|Hitem:2589::::::::::::::|h[Linen Cloth]|h|r",  -- a link the addon saw (optional)
    },
  },

  -- Market data, by source, then by AH. The AH key is "<realm>-<faction>", the same as the
  -- site's serverKeyFor(character). Only "auctioneer" exists in v1.
  -- An export only refreshes the AH the current character is on; data for other AHs
  -- from earlier sessions is kept.
  market = {
    auctioneer = {
      ["Realm-Alliance"] = {
        addonVersion = "4.0.0",          -- Auctioneer's version
        auctioneerServerKey = "Realm-Alliance",  -- AucAdvanced.GetFaction(), for reference
        collectedAt  = 1765799000,       -- when the addon read these prices
        lastScanAt   = 1765790000,       -- when Auctioneer last scanned, if exposed (not yet collected)
        prices = {
          ["2589"] = {
            marketValue = 210,           -- copper per unit, Auctioneer's market price
            seenCount   = 340,           -- how often seen, if available (confidence signal)
            stats = {                    -- per Auctioneer stat module, raw values (TBC)
              ["Stat-Simple"]    = { … },
              ["Stat-Histogram"] = { … },
            },
            current = {                  -- from the most recent scan, if available
              minBuyout = 180, numAuctions = 12, quantity = 240,
            },
          },
        },
      },
    },
  },
}
```

TBC = to be confirmed once we've looked at the actual Forever client and the Auctioneer (Forever) API. See [open-questions.md](open-questions.md).

## Field notes

| Field | Notes |
|---|---|
| `bound` | Soulbound items can't be auctioned. The site excludes them with reason "soulbound". |
| `locations.*.updatedAt` | Lets the site warn about stale bank/mail data. |
| `items[*].vendorPrice` | Needed for vendor-vs-auction decisions and for deposit calculation. |
| `market.auctioneer[serverKey].prices` | Prices for every itemKey held by any character in the file who uses the same AH as the current character. Later it may add a configurable watch-list. |
| `items` | Only items some character still holds. The addon prunes the rest on each refresh. |
| `characters` | Every character on the account that has run the addon. The site also merges characters across several uploaded files (several WoW accounts): see [ADR-0006](decisions/0006-local-data-library.md). |
| `stats`, `current` | **Not collected yet** (addon v0.1.0 only exports `marketValue` and `seenCount`). |
| `stats` (planned) | Raw per-module output, so strategies can use richer data without an addon change. The exact shape depends on Auctioneer and is to be confirmed. |

## Versioning and migrations

- The site holds `migrations[n]: (raw vN) → raw vN+1` and applies them in order up to the latest version.
- Files with a `schemaVersion` newer than the site knows about are rejected with a friendly "please refresh the site" message. Files older than the oldest supported version are rejected with "please update the addon".
- Every version has at least one fixture in `fixtures/` (e.g. `export-v1-basic.lua`). Fixtures for old versions are kept to test migrations.

## Possible later additions

- A copy/paste export string (shown in an in-game dialog) as an alternative to finding the SavedVariables file.
- Sales history (e.g. from Auctioneer's BeanCounter module, if present in Forever).
- Profession and recipe data, for crafting and disenchanting strategies.
