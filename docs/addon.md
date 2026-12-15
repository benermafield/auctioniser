# The Auctioniser addon

> Status: **v0.2.0 written, not yet tested in the real game.** It passes the simulated-client tests in `addon/tests/`. Items marked *unverified* below still need checking in game (see the [in-game checklist](#in-game-test-checklist)).

## Purpose

Collect everything the website needs and write it to `AuctioniserDB` (see [export-format.md](export-format.md)). The addon **gathers facts. It doesn't make recommendations.** Keeping it thin means better recommendations rarely need an addon update.

## Platform facts (WoW: Forever)

Learned from open-source Forever addons ([BagValue](https://github.com/ckpei7ka/BagValue), [Dwarf Explorer's Bible](https://github.com/masterred92/DwarfExplorersBible)) in December 2026:

| Fact | Detail |
|---|---|
| Client / interface | Build 1.60.1, TOC `## Interface: 16001` |
| Install folder | `World of Warcraft\_forever_\Interface\AddOns\Auctioniser` (not `_retail_` or `_classic_`) |
| Lua | 5.1: no `goto`, `//` or bitwise operators |
| Containers | `C_Container.GetContainerNumSlots` / `GetContainerItemInfo` (table with `itemID`, `stackCount`, `hyperlink`, `isBound`) |
| Bags | Backpack `0`, bags `1..NUM_BAG_SLOTS`, plus `Enum.BagIndex.ReagentBag` if present |
| Bank | Character bank tabs: `Enum.BagIndex.CharacterBankTab_1 + i` for `i < NUM_CHARACTER_BANK_SLOTS`. Readable only while the bank is open |
| Items | `C_Item.GetItemInfo` (sell price is return 11). Uncached items: `C_Item.RequestLoadItemDataByID` |
| Auctionator | `Auctionator.API.v1.GetAuctionPriceByItemLink(callerID, link)` / `…ByItemID(callerID, itemID)` → lowest buyout in copper. Auctionator type-checks: `callerID` must be a string and `itemID` a number |
| Realm name | `GetRealmName()` can be empty on Forever. We fall back to `"Forever"` |
| Combat | Some values are "secret" in combat (`issecretvalue`). We don't scan in combat |

Older-client fallbacks (global `GetContainerItemInfo`, `GetItemInfo`, `BANK_CONTAINER` + bank bags, classic owner-auction list) are also implemented and tested, in case Forever differs.

## Files

```
addon/Auctioniser/
├── Auctioniser.toc          # Interface 16001, SavedVariables: AuctioniserDB, OptionalDeps: Auctionator
├── Core.lua                 # namespace, event dispatch (pcall per handler), DB init, ready callbacks
├── Compat.lua               # API wrappers: C_Container/C_Item with legacy fallbacks, realm, timers, combat
├── ItemKey.lua              # item link → itemKey (see export-format.md#item-identity)
├── Collectors/
│   ├── ItemInfo.lua         # item details per itemKey; waits for uncached items
│   ├── Character.lua        # name, realm, faction, class, level, money; ServerKey()
│   ├── Containers.lua       # bags (always), bank (while open)
│   ├── Mail.lua             # inbox attachments (while open)
│   └── Auctions.lua         # own active auctions (while AH open), modern + classic APIs
├── Sources/
│   └── Auctionator.lua      # prices via Auctionator.API.v1
└── Export.lua               # Refresh(), pruning, PLAYER_LOGOUT, /aucz slash command

addon/tests/                 # NOT shipped: simulated client + scenarios (see Testing)
```

To add a data type, write a collector that stores into the current character (or a new top-level key), update the export spec, and add a scenario. To add another price addon (e.g. TSM), add a file under `Sources/`, store under `market.<source>`, and add the source to the site's `MARKET_SOURCES`.

## When data is collected

| Trigger | Collects |
|---|---|
| `PLAYER_LOGIN` | character, bags |
| `BAG_UPDATE_DELAYED` | bags (and bank, if open). In combat: deferred until `PLAYER_REGEN_ENABLED` |
| `PLAYER_MONEY`, `PLAYER_LEVEL_UP` | character |
| `BANKFRAME_OPENED` (+1s), `PLAYERBANKSLOTS_CHANGED`, `BANKFRAME_CLOSED` | bank |
| `MAIL_INBOX_UPDATE`, `MAIL_CLOSED` (after `MAIL_SHOW`) | mail (first 50 mails only, a server limit) |
| `AUCTION_HOUSE_SHOW` → `OWNED_AUCTIONS_UPDATED` (modern) or `AUCTION_OWNED_LIST_UPDATE` (classic) | own auctions (sold ones skipped) |
| `GET_ITEM_INFO_RECEIVED` | item details that weren't cached yet |
| `PLAYER_LOGOUT` and `/aucz export` | **Refresh:** all of the above that's readable, item details, prune unused items, **Auctionator prices** for every item held by any character on the current AH, client info, `exportedAt` |

Item details are refreshed once per session per item.

## Auctionator integration

Decision record: [ADR-0007](decisions/0007-auctionator-price-source.md).

- Isolated in `Sources/Auctionator.lua`. We **call** Auctionator's public API (`Auctionator.API.v1`) and never read its saved files ([ADR-0003](decisions/0003-export-via-savedvariables.md)).
- For each item: `GetAuctionPriceByItemLink` (falling back to `…ByItemID`) gives the **lowest buyout when Auctionator last saw the item**. `GetAuctionAgeBy…` gives how many days old that price is. `IsAuctionDataExactBy…` says whether it's for this exact variant or a fallback.
- Auctionator answers for the current auction house. We store prices under our own key `<realm>-<faction>`, which matches the site's `serverKeyFor()`.
- Auctionator's price is a snapshot (lowest listing), not a long-run average. Strategies have to allow for that: an old price or a single cheap listing can mislead. Price age helps.
- Prices are only as fresh as the player's last Auctionator scan. The `/aucz export` tip reminds them to scan.

## Slash commands

`/auctioniser` or `/aucz`:
- `export`: refresh everything now, then tell the player to `/reload` and where the file is.
- `status`: what's recorded for this character, how fresh it is, Auctionator status, items still loading.
- anything else: help.

## Testing

**Simulated client:** `lua5.1 addon/tests/run.lua` (from the repo root).
- `addon/tests/wowmock.lua` is a small fake WoW client: game APIs, events, timers, bags, bank, mail, AH, Auctionator (with its argument type checks). It loads the addon files listed in the TOC into a fresh environment for each scenario.
- `addon/tests/run.lua` holds the scenarios: a full session plus an alt's session, pruning, legacy APIs, no Auctionator + slash commands, Auctionator without the by-link functions, removing old Auctioneer data, a newer-schema file.
- The main scenario's saved file is written in the client's SavedVariables layout and compared with **`fixtures/export-v1-addon-sim.lua`**. The website's tests load that same fixture, so **addon output and site input are checked against each other.** After an intended change, run `lua5.1 addon/tests/run.lua --update` and review the fixture diff.
- CI runs a syntax check (`luac5.1 -p`) and these tests on every push.

The mock is only as good as our knowledge of the real API. **In-game testing is still required.**

### In-game test checklist

Run on a real Forever client, then upload the file to the site:

- [ ] Addon loads with no errors and isn't flagged "out of date" (interface 16001)
- [ ] `/aucz status` after login: bags count looks right
- [ ] Item with a random suffix gets an `itemKey` with `:suffix`, and the right name on the site
- [ ] Open bank: bank count right (are the character-bank-tab IDs correct?)
- [ ] Open mailbox with attachments: mail count right
- [ ] Open AH: own auctions recorded. **Which event fires on Forever: `OWNED_AUCTIONS_UPDATED` or `AUCTION_OWNED_LIST_UPDATE`?**
- [ ] With Auctionator installed and a full scan done: `/aucz export`, `/reload`, and prices appear on the site with sensible ages
- [ ] A random-suffix item: does Auctionator give it its own price, or is it flagged "another variant"?
- [ ] Log in on an alt: both characters appear on the site
- [ ] Is the realm name empty? Then the character shows as `Name-Forever`
- [ ] Combat: loot in combat, bags update after combat

Once a real file exists, anonymise it (rename characters and realms) and add it to `fixtures/`.

## Distribution

CI zips `addon/Auctioniser/` (version from the TOC's `## Version:`) into the site's `downloads/` folder on every deploy. The site's Import page shows the download link from `downloads/latest.json`. To release a new version, bump `## Version:` in the TOC and push. Publishing on CurseForge may come later.
