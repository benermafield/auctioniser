# Export format specification

> Status: **schemaVersion 1, written by addon v0.4.2** (not yet confirmed against the real game). 0.3.0 added full-scan listings and price history as optional fields, and 0.4.0 added the optional `settings` field (no version bump: [rule 2](#design-rules)). Field names and structure may still change until the first addon release. After that, changes need a version bump and a migration.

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

  -- Static item information, once per itemKey (shared across characters). Covers items any
  -- character holds and items in a stored full scan. A scanned item the client hadn't loaded
  -- may only have name and quality.
  items = {
    ["2589"] = {
      name = "Linen Cloth", quality = 1, itemLevel = 5, requiredLevel = 0,
      classID = 7, subclassID = 5, maxStack = 20, vendorPrice = 13,  -- copper, per unit
      bindType = 0, icon = 132889,
      link = "|cffffffff|Hitem:2589::::::::::::::|h[Linen Cloth]|h|r",  -- a link the addon saw (optional)
    },
  },

  -- Prices, by source, then by AH. The AH key is "<realm>-<faction>", the same as the
  -- site's serverKeyFor(character), or "<realm>-Neutral" for the goblin towns' auction
  -- house. Only "auctionator" exists (ADR-0007, ADR-0009).
  -- An export only refreshes the AH the current character is on; data for other AHs
  -- from earlier sessions is kept.
  market = {
    auctionator = {
      ["Realm-Alliance"] = {
        addonVersion = "10.0.0",         -- Auctionator's version
        collectedAt  = 1765799000,       -- when the addon read these prices
        scanDay0     = 1420070400,       -- Auctionator's day 0 (Constants.SCAN_DAY_0), for history dates

        -- The latest Auctionator Full Scan, if one was recorded (ADR-0009). Kept until the next
        -- scan replaces it.
        listings = {
          scannedAt = 1765798700,
          auctions  = 10412,             -- auctions in the scan
          items = {
            ["2589"] = {
              ladder   = "180:40:2,200:10:1",  -- "unitPrice:quantity:auctions", cheapest first, ≤ 30 levels
              levels   = 35,             -- only when there were more levels than the ladder keeps
              quantity = 50,             -- buyable units over all levels
              auctions = 3,
              sellers  = 2,              -- distinct other sellers (no names are stored)
              own      = 40,             -- units listed by this account's characters (not in the ladder)
              history  = "4001:180:50,4000:190:80",  -- see prices[*].history
            },
          },
        },

        prices = {
          ["2589"] = {
            minBuyout = 180,             -- copper per unit: lowest buyout when Auctionator last saw it
            ageDays   = 0,               -- how old that price was when read (0 = seen that day)
            history   = "4001:180:50,4000:190:80,3999:210",  -- "day:lowest[:available]", newest first, ≤ 21 days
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
| `history` (on prices and listings) | Auctionator's daily lowest price, and how many were listed that day when known. `day` is Auctionator's day number: the date is `scanDay0 + day × 86400`. Without `scanDay0`, the site takes the newest day in the file to be the day of `collectedAt`. Read through Auctionator internals ([ADR-0009](decisions/0009-auctionator-scan-and-history.md)), so it may be absent. |
| `listings` | Written when an Auctionator Full Scan completes. Ladders exclude bid-only auctions and the account's own auctions (matched by character name on this realm). Unit price = auction buyout ÷ count, rounded. Encoded as strings to keep the file small (thousands of items). |
| `listings.items[*].levels` | Only present when the ladder was capped. `quantity` and `auctions` still cover every level. |
| Neutral AH | Detected from the zone name (Booty Bay, Gadgetzan, Everlook; English client names only) when the AH opens. Elsewhere, or in other languages, the faction AH is assumed. |
| `items` | Only items some character still holds. The addon prunes the rest on each refresh. |
| `settings` | Optional, written by addon 0.4.0+: `{ strategyId, house, params = { [strategyId] = { key = value } } }`, the in-game panel's choices and the settings pasted from the site. The site ignores it. Not part of the contract: no schema bump. |
| `characters` | Every character on the account that has run the addon. The site also merges characters across several uploaded files (several WoW accounts): see [ADR-0006](decisions/0006-local-data-library.md). |

## Settings string (site → addon)

Strategy settings go the other way, from the site to the addon, as a short line of text the player copies (the **Copy to addon** button on the Recommendations page) and pastes into the in-game panel's Settings box ([ADR-0010](decisions/0010-in-game-recommendations.md)). Chat can't be used: its input is capped at 255 characters.

```
AUC1:flipping:reservePercent=25,minProfit=20000,duration=24h
│  │ │        └─ key=value pairs, comma-separated, only values that differ from the defaults
│  │ └─ strategy id
│  └─ settings-string version (1)
└─ prefix
```

- **Values:** numbers are plain decimals (`1.5`, `-3`; no exponents), with money in copper. Booleans are `true`/`false` (`1`/`0` also accepted). Selects use the option's value (`8h`).
- **Order:** keys follow the strategy's parameter order. `AUC1:flipping:` (nothing after the second colon) means all defaults.
- **Decoding** (`web/src/core/recommend/settingsString.ts` and `addon/Auctioniser/Recommend/Engine.lua`, same rules):
  - Surrounding whitespace is ignored, around the whole string and around each pair.
  - The wrong prefix or an unknown version or strategy rejects the line.
  - An unknown key, a bad value or an unknown option is skipped with a warning; the default is used for it.
  - Numbers outside the parameter's range are clamped, with a warning.
- **In the panel:** one string per line, so several strategies can be pasted at once. The last line's strategy becomes the active one. The panel stores only the keys given, per strategy, in `AuctioniserDB.settings.params`.
- **Changes:** a new parameter needs no version bump (older addons ignore it with a warning). A change in meaning or syntax bumps the version (`AUC2`). Both decoders are checked against the same cases in `fixtures/strategy-parity.lua`.

## Versioning and migrations

> **History:** addon 0.1.0 wrote Auctioneer data under `market.auctioneer` (`marketValue`, `seenCount`). Addon 0.2.0 replaced it with `market.auctionator` *without* a schema bump: 0.1.0 was public for under a day and no real files with Auctioneer data were expected. The site ignores `market.auctioneer` with a warning, and addon 0.2.0 deletes it from the saved file. Changes after this follow the rules below.

- The site holds `migrations[n]: (raw vN) → raw vN+1` and applies them in order up to the latest version.
- Files with a `schemaVersion` newer than the site knows about are rejected with a friendly "please refresh the site" message. Files older than the oldest supported version are rejected with "please update the addon".
- Every version has at least one fixture in `fixtures/` (e.g. `export-v1-basic.lua`). Fixtures for old versions are kept to test migrations.

## Possible later additions

- A copy/paste export string (shown in an in-game dialog) as an alternative to finding the SavedVariables file.
- Sales history (e.g. from the mailbox's "Auction successful" mails).
- Real demand: compare consecutive full scans. An auction gone well before it would expire most likely sold. Today, strategies only estimate demand from how much the number listed changes each day.
- Profession and recipe data, for crafting and disenchanting strategies.
