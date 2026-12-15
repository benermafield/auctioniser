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

The addon derives `itemKey` from the item link (item string). Other link parts (enchant, gems, unique ID) are dropped, because the AH treats those copies as the same item.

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

  -- Prices, by source, then by AH. The AH key is "<realm>-<faction>", the same as the
  -- site's serverKeyFor(character). Only "auctionator" exists (ADR-0007).
  -- An export only refreshes the AH the current character is on; data for other AHs
  -- from earlier sessions is kept.
  market = {
    auctionator = {
      ["Realm-Alliance"] = {
        addonVersion = "10.0.0",         -- Auctionator's version
        collectedAt  = 1765799000,       -- when the addon read these prices
        prices = {
          ["2589"] = {
            minBuyout = 180,             -- copper per unit: lowest buyout when Auctionator last saw it
            ageDays   = 0,               -- how old that price was when read (0 = seen that day)
          },
          ["15215:1027"] = {
            minBuyout = 139900,
            ageDays   = 3,
            exact     = false,           -- Auctionator only had another variant's price (e.g. the base item)
          },
        },
      },
    },
  },
}
```

## Field notes

| Field | Notes |
|---|---|
| `bound` | Soulbound items can't be auctioned. The site excludes them with reason "soulbound". |
| `locations.*.updatedAt` | Lets the site warn about stale bank/mail data. |
| `items[*].vendorPrice` | Needed for vendor-vs-auction decisions and for deposit calculation. |
| `market.auctionator[serverKey].prices` | Prices for every itemKey held by any character in the file who uses the same AH as the current character. Items Auctionator has never seen have no entry. Later it may add a configurable watch-list. |
| `prices[*].ageDays` | Age **when the addon read it**. The site adds the days since `collectedAt` to get today's age. |
| `prices[*].exact` | Only written when `false`. Absent means exact. |
| `items` | Only items some character still holds. The addon prunes the rest on each refresh. |
| `characters` | Every character on the account that has run the addon. The site also merges characters across several uploaded files (several WoW accounts): see [ADR-0006](decisions/0006-local-data-library.md). |

## Versioning and migrations

> **History:** addon 0.1.0 wrote Auctioneer data under `market.auctioneer` (`marketValue`, `seenCount`). Addon 0.2.0 replaced it with `market.auctionator` *without* a schema bump: 0.1.0 was public for under a day and no real files with Auctioneer data were expected. The site ignores `market.auctioneer` with a warning, and addon 0.2.0 deletes it from the saved file. Changes after this follow the rules below.

- The site holds `migrations[n]: (raw vN) → raw vN+1` and applies them in order up to the latest version.
- Files with a `schemaVersion` newer than the site knows about are rejected with a friendly "please refresh the site" message. Files older than the oldest supported version are rejected with "please update the addon".
- Every version has at least one fixture in `fixtures/` (e.g. `export-v1-basic.lua`). Fixtures for old versions are kept to test migrations.

## Possible later additions

- A copy/paste export string (shown in an in-game dialog) as an alternative to finding the SavedVariables file.
- Sales history (e.g. from the mailbox's "Auction successful" mails).
- Auctionator price history (it keeps several days of prices), if its API exposes it.
- Profession and recipe data, for crafting and disenchanting strategies.
