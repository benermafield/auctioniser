# The Auctioniser addon

> Status: **v0.4.3 written, not yet fully tested in the real game.** It passes the simulated-client tests in `addon/tests/`. Items marked *unverified* below still need checking in game (see the [in-game checklist](#in-game-test-checklist)).

## Purpose

1. **Gather facts** for the website and write them to `AuctioniserDB` (see [export-format.md](export-format.md)).
2. **Recommend and buy in game** (since 0.4.0, [ADR-0010](decisions/0010-in-game-recommendations.md)). A simple panel runs Lua ports of the site's strategies on the latest Full Scan, and buys a recommendation when the player clicks. The site stays the place for deeper analysis and for tuning settings, which are pasted into the panel.

## Platform facts (WoW: Forever)

Learned from open-source Forever addons ([BagValue](https://github.com/ckpei7ka/BagValue), [Dwarf Explorer's Bible](https://github.com/masterred92/DwarfExplorersBible), [AH Tracker](https://github.com/JordanRheeder/ah-tracker), [AuctionatorSniperBuyout](https://github.com/G-Mein/auctionator-sniper), [CaerdonWardrobe](https://github.com/Caerdon/CaerdonWardrobe)) in December 2026:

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
| Auction house | Modern `C_AuctionHouse` (commodities and items, `ReplicateItems` full scans), per other Forever addons. Durations: short = 2h, middle = 8h. Neutral AH in Booty Bay, Gadgetzan and Everlook (15% cut, others 5%) |
| Auctionator internals | `Auctionator.EventBus:Register(listener, { Auctionator.FullScan.Events.ScanComplete })` passes every auction of a Full Scan (`replicateInfo`: [3] count, [10] buyout, [14] owner, [17] itemID). `Auctionator.Database:GetPriceHistory(dbKey)` gives `{ rawDay, minSeen, available }` per day. See [ADR-0009](decisions/0009-auctionator-scan-and-history.md) |
| Random suffixes | One report says Forever item links carry "of the Bear" as **bonus IDs** (link field 13 on), not the classic suffix field 7. Unconfirmed: see open question Q15 |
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
│   ├── Auctionator.lua      # prices via Auctionator.API.v1; price history via Auctionator.Database
│   └── AuctionatorScan.lua  # every listing from Auctionator's Full Scan event; neutral AH detection
├── Recommend/               # Lua port of the site's strategies (ADR-0010)
│   ├── Engine.lua           # registry, params (sanitise, settings strings), frame-spread runner, money format
│   ├── Stats.lua            # market stats (median, MAD, Hampel, history stats, ladder median), AH fees
│   ├── Input.lua            # strategy input from AuctioniserDB: decode ladders/history, holdings, houses
│   └── Strategies/          # Flipping.lua, VendorFlip.lua: one file per strategy, R.Register({...})
├── UI/
│   ├── Buyer.lua            # live re-check and purchases through C_AuctionHouse (one click each)
│   └── Panel.lua            # the /aucz window, settings paste box, button on the AH frame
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
| `AUCTION_HOUSE_SHOW` | which auction house: faction or neutral (zone name) |
| Auctionator **Full Scan complete** (its EventBus) | price ladder per item, own auctions and seller counts, details of scanned items, and their price history, spread over frames |
| `PLAYER_LOGOUT` and `/aucz export` | **Refresh:** all of the above that's readable, item details, prune unused items (kept if held or in a stored scan), **Auctionator prices and history** for every item held by any character on the current AH (the stored scan is kept), client info, `exportedAt` |

Item details are refreshed once per session per item.

## Auctionator integration

Decision records: [ADR-0007](decisions/0007-auctionator-price-source.md), [ADR-0009](decisions/0009-auctionator-scan-and-history.md).

- Isolated in `Sources/`. We **call** Auctionator in-game and never read its saved files ([ADR-0003](decisions/0003-export-via-savedvariables.md)). Data comes from Auctionator's scans. Our own AH queries happen only when buying (see below), and go through Auctionator's request queue (`Auctionator.AH.Queue`) when it has one.
- **Full Scan:** when the player runs Auctionator's Full Scan, `AuctionatorScan.lua` gets every auction through Auctionator's EventBus. It stores, per item, the price ladder (cheapest 30 unit prices with quantity and auction count), buyable quantity, distinct other sellers (count only) and units listed by the account's own characters. It also reads each scanned item's price history. A big auction house has well over 100,000 auctions, so all this is spread over frames (`ns.StartJob`, about 8 ms a frame): done in one go, the game stops the script for running too long. Chat says "reading Auctionator's full scan (N auctions)..." when the scan arrives and "recorded a full scan…" when it's stored. If recording fails, the error is said in chat and the scan is kept in memory, so `/aucz rescan` can try again without waiting for another scan. If nothing in the scan could be read, chat describes its first entry so it can be reported.
- **Replicate mode needed:** on the modern auction house, Auctionator's Full Scan button runs a **summary** scan unless its replicate option is on (`Auctionator.Config.Options.REPLICATE_SCAN`, labelled "Use alternate slower scan mode by default" under Options, Advanced). That option is **off by default**. A summary scan only has each item's lowest price and total quantity, and fires a different event (`IncrementalScan.Events.ScanComplete`). The addon listens for that too, but only to explain in chat that recommendations need the replicate scan. `/aucz replicate` turns the option on (`/aucz replicate off` undoes it). The addon never changes it unasked. `/aucz status` and the panel's no-scan message show the current mode. The replicate scan can be run once every 15 minutes.
- **Price history:** `Auctionator.Database:GetPriceHistory(dbKey)`, with `dbKey` from `Auctionator.Utilities.DBKeyFromLink` (else the item ID). Up to 21 days, newest first.
- Scan and history use Auctionator internals rather than its promised API: every call is checked and `pcall`'d, so a change in Auctionator means missing data, not errors.
- For each item: `GetAuctionPriceByItemLink` (falling back to `…ByItemID`) gives the **lowest buyout when Auctionator last saw the item**. `GetAuctionAgeBy…` gives how many days old that price is. `IsAuctionDataExactBy…` says whether it's for this exact variant or a fallback.
- Auctionator answers for the current auction house. We store prices under our own key `<realm>-<faction>`, which matches the site's `serverKeyFor()`.
- Auctionator's price is a snapshot (lowest listing), not a long-run average. Strategies have to allow for that: an old price or a single cheap listing can mislead. Price age helps.
- Prices are only as fresh as the player's last Auctionator scan. The `/aucz export` tip reminds them to scan.

## In-game recommendations (0.4.0)

[ADR-0010](decisions/0010-in-game-recommendations.md). Open with `/aucz` or the **Auctioniser** button above the Auction House window. Escape closes it.

- **Top:** a **Strategy** button cycles through the strategies, and a **House** button cycles between the faction and neutral auction houses (when both have data). At the AH, the house you're standing at is used. **Settings** and **Refresh** buttons sit alongside.
- **Summary:** gold (live), budget after the reserve, planned spend, expected profit and the Full Scan's age. Notes come next, including "Your settings: …" when pasted settings are in use.
- **List:** item, action, quantity (bought / wanted once you've bought some), pay at most, sell at and profit. It scrolls with the mouse wheel or the slider. Hover over a row for the item tooltip, the reasons and the confidence. Rows over budget are greyed.
- **No recent scan:** a clear message says to run Auctionator's Full Scan. The list refreshes by itself when a scan has been recorded (after its price history is read).
- **Work spread over frames:** decoding the scan and running the strategy happen in a coroutine. Each frame gets about 8 ms of work (`R.SLICE_MS`), so a large scan doesn't stutter the game.
- **Settings:** the Settings view has a multi-line box. Paste one or more settings strings from the site (**Copy to addon** on the Recommendations page) and click **Apply**. Bad values are clamped or skipped and explained. **Use defaults** clears that strategy's settings. Everything is stored account-wide in `AuctioniserDB.settings`.

### Buying (stage 2)

Click a row, then the button at the bottom right (`UI/Buyer.lua`):

1. With the AH open, the addon searches the live listings for the item (`C_AuctionHouse.SendSearchQuery`). It works out what one click may buy:
   - only listings at or below the recommendation's **pay at most**;
   - other people's listings only (rows that contain your own auctions are skipped);
   - never more than the recommended quantity still wanted.
2. **Stackable goods (commodities)** take two clicks:
   - Click 1, **Buy N for X**, asks the game to lock a price (`StartCommoditiesPurchase`).
   - If the locked total is higher than the check showed, the lock is cancelled and the listings are checked again. Otherwise the button becomes **Confirm N for X**.
   - Click 2 buys (`ConfirmCommoditiesPurchase`).

   The game buys the cheapest units as a block, so the guarantee is on the total: never more than the check showed. That total only counted units at or below the max.
3. **Single auctions** take one click each: the cheapest suitable auction (per unit, no bigger than what's still wanted) is bought at its buyout (`PlaceBid`).
4. After every purchase it checks again, until the quantity is bought (**done**) or nothing at or below the max is left.
5. **Safety stops:**
   - no gold for the purchase;
   - the AH not open;
   - in combat;
   - no answer from the AH within 6 seconds;
   - an AH error message.

   Closing the panel or the AH cancels a pending lock. Purchases are only ever called from the button's click (the game requires one).

Posting what you bought (stage 3) is on the [roadmap](roadmap.md).

### Keeping the Lua in step with the site

See [recommendation-engine.md](recommendation-engine.md#in-game-port-and-parity). In short:

1. Change the TypeScript.
2. Run `npm run parity:update` in `web/`.
3. Make `lua5.1 addon/tests/run.lua` pass.

## Slash commands

`/auctioniser` or `/aucz`:
- (nothing): open or close the recommendations panel.
- `export`: refresh everything now, then tell the player to `/reload` and where the file is.
- `status`: what's recorded for this character, how fresh it is, Auctionator status, stored full scans (and whether the last one failed), items still loading.
- `rescan`: record the last full scan again, if recording it failed.
- `replicate` / `replicate off`: turn Auctionator's replicate Full Scan mode on or off (see [Auctionator integration](#auctionator-integration)).

**Errors:** the game hides Lua errors unless they're turned on (`/console scriptErrors 1`) or BugSack is installed. So the addon also says each distinct error once in chat (`ns.ReportError`), as well as passing it to the game's error handler.
- `help` (or anything else): the list of commands.

## Testing

**Simulated client:** `lua5.1 addon/tests/run.lua` (from the repo root).
- `addon/tests/wowmock.lua` is a small fake WoW client: game APIs, events, timers, bags, bank, mail, AH, Auctionator (with its argument type checks). It loads the addon files listed in the TOC into a fresh environment for each scenario.
- `addon/tests/run.lua` holds the scenarios: a full session (including a Full Scan) plus an alt's session, the neutral auction house, capped price ladders, a big scan spread over frames, a failed scan reported in chat and retried with `/aucz rescan`, an unreadable scan, a summary-mode scan and `/aucz replicate`, pruning, legacy APIs, no Auctionator + slash commands, Auctionator without the by-link functions, removing old Auctioneer data, a newer-schema file.
- The mock's Auctionator also has the internals we use: EventBus, `FullScan.Events.ScanComplete` (`g.fullScan(auctions)` fires it), `Database:GetPriceHistory`, `Utilities.DBKeyFromLink`, `Constants.SCAN_DAY_0`, `AH.Queue` and `AH.GetItemKeyInfo`.
- **Events:** like the real client, registering an event the client doesn't have is an error. The modern (Forever) client lacks the classic auction events, and the legacy client lacks the modern ones. `ns.On` skips events the client doesn't know.
- **UI widgets** are simulated too: `CreateFrame` returns widgets that allow only the methods the real client has for that widget type, and only known templates. A typo in UI code fails the tests. Layout isn't simulated.
- **Purchases:** the mock's `C_AuctionHouse` has searches, commodity locks, purchases and `PlaceBid`. Purchases outside a click (`g.click(button)`) are recorded as blocked actions, and the tests fail on them.
- `addon/tests/parity.lua`: runs the Lua strategies on every case in `fixtures/strategy-parity.lua` and checks they match the site's results. It also checks the parameter specs and the settings-string decoding.
- `addon/tests/panel.lua`:
  - the panel lists the same flips as the site, with the right columns and tooltip reasons;
  - the no-scan and stale-scan messages, and switching auction house;
  - pasting settings (clamping, several lines, bad lines), cycling strategies, defaults, saved settings;
  - work spread over frames, refreshing after a Full Scan, and the AH button;
  - buying: a commodity bought in two clicks, never above the max; a price rise between check and lock; single auctions with `PlaceBid`; not enough gold; closing the AH cancels a lock; timeouts.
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
- [ ] A random-suffix item: does Auctionator give it its own price, or is it flagged "another variant"? Does its link use field 7 or bonus IDs (Q15)?
- [ ] `/aucz replicate` first (Auctionator's Full Scan button runs a summary scan by default, which has no listings: 0.4.0 and 0.4.1 said nothing in that case). A summary scan now gets a chat message explaining this
- [ ] Run an Auctionator **Full Scan**: chat says "reading Auctionator's full scan (N auctions)...", then "recorded a full scan: N auctions of M items" with sensible numbers, without the game freezing. `/aucz status` lists it. (0.4.0 said nothing on a real 38,000-item scan: fixed in 0.4.1 by spreading the work over frames and reporting errors in chat)
- [ ] After the scan, `/reload` and upload: the Recommendations page shows flips. Spot-check one item's listings against the AH
- [ ] Price history arrives (the flip's details show "Days of history" above 0). If not, `Auctionator.Database:GetPriceHistory` may have changed
- [ ] Your own auctions are excluded from the ladder (`own` in the file)
- [ ] At a goblin-town AH, the scan is stored under `<realm>-Neutral`
- [ ] Deposits: post an item for 2h/8h/24h and compare the deposit with 5%/20%/60% of its vendor price (Q4)
- [ ] **Panel:** `/aucz` opens it (and closes it again); Escape closes it; it can be dragged. The Auctioniser button appears above the AH window
- [ ] Panel after a Full Scan: the same flips as the site for the same scan. Gold, budget and scan age look right. Hover shows the reasons. Scrolling with the wheel and slider works
- [ ] Panel with no scan (or at the other auction house): the "No Auctionator Full Scan" message
- [ ] Settings: on the site, change a setting and click **Copy to addon**. In game, Settings → paste (Ctrl+V) into the box → Apply: "Settings applied". The list changes accordingly. It survives `/reload`
- [ ] **Buy a stackable item** (herb or cloth) cheaply: click the row. The status shows how many are available at or below the max. Click **Buy**, then the button turns into **Confirm** with the same price. Confirm: chat says "Bought N …" and the gold drops by that amount (Q19)
- [ ] **Buy a non-stackable item** (if a flip comes up): one click buys one auction via `PlaceBid` (Q19)
- [ ] Close the AH while the button says Confirm: nothing is bought
- [ ] A big Full Scan: opening the panel doesn't freeze the game
- [ ] Log in on an alt: both characters appear on the site
- [ ] Is the realm name empty? Then the character shows as `Name-Forever`
- [ ] Combat: loot in combat, bags update after combat

Once a real file exists, anonymise it (rename characters and realms) and add it to `fixtures/`.

## Distribution

CI zips `addon/Auctioniser/` (version from the TOC's `## Version:`) into the site's `downloads/` folder on every deploy. The site's Import page shows the download link from `downloads/latest.json`. To release a new version, bump `## Version:` in the TOC and push. Publishing on CurseForge may come later.
