# The Auctioniser addon

> Status: **planning**. Nothing implemented. Check the API names below against the actual Forever client before relying on them.

## Purpose

Collect everything the website needs and write it to `AuctioniserDB` (see [export-format.md](export-format.md)). The addon **gathers facts. It doesn't make recommendations.** Keeping it thin means better recommendations rarely need an addon update.

## Platform facts that shape the design

- **WoW: Forever runs on the modern addon API** (per community guides). Many Classic-era addons needed rewrites for it. Expect `C_Container.*`, `C_Item.*` and similar namespaced APIs, not the old global functions. *To verify.*
- **Addons go in the Forever install's own `Interface/AddOns` folder** (reportedly under `_forever_`), separate from Classic's. *To verify.*
- **The only output is SavedVariables**, written on logout, `/reload` or exit. The user must `/reload` (or log out) before uploading. The site and the addon should both say so clearly.
- **Some data is only readable while a UI is open.** Bank contents need the bank open. Mail needs the mailbox open. Owned auctions need the AH open. The addon caches each one when it can, and stamps it with `updatedAt`.
- **Item info can be uncached.** `GetItemInfo`-style calls may return nothing until the client has loaded the item. The addon must handle the "item info received" event and fill in gaps.
- **Auctioneer is optional at runtime.** If it's missing or not loaded, export inventory without `market.auctioneer` and let the site explain what's missing. List Auctioneer as `## OptionalDeps` so it loads first when present.

## Planned file layout

```
addon/Auctioniser/
├── Auctioniser.toc          # Interface version, SavedVariables: AuctioniserDB, OptionalDeps: Auctioneer…
├── Core.lua                 # namespace, event frame, init, slash commands, schema constants
├── ItemKey.lua              # item link → itemKey (see export-format.md#item-identity)
├── Collectors/
│   ├── Character.lua        # name, realm, faction, class, level, money
│   ├── Bags.lua
│   ├── Bank.lua             # on BANKFRAME_OPENED / bag updates while open
│   ├── Mail.lua             # on MAIL_SHOW / MAIL_INBOX_UPDATE
│   ├── Auctions.lua         # player's own auctions while AH open
│   └── ItemInfo.lua         # static item info for every itemKey seen
└── Sources/
    └── Auctioneer.lua       # market data via Auctioneer's API (adapter)
```

**Collectors** and **sources** share a small registration pattern (`Auctioniser:RegisterCollector(name, impl)`). Adding a data type, or another market addon later (e.g. Auctionator, TSM), means a new file plus a schema update, not changes to the core.

## When data is collected

| Trigger | Collects |
|---|---|
| `PLAYER_LOGIN`, `PLAYER_LOGOUT`, bag/money update events | character, bags |
| Bank opened / changed while open | bank |
| Mailbox opened / inbox update | mail |
| AH opened / owned auctions update | own auctions |
| `PLAYER_LOGOUT` (just before the save) | market prices from Auctioneer for every known itemKey; item info |
| `/auctioniser export` (or `/aucz`) | everything available now, then tells the user to `/reload` |

Market data is gathered at logout and on the export command, not continuously, to avoid wasted work. *Check that Auctioneer's API still answers during `PLAYER_LOGOUT`. If it doesn't, gather on the export command and when the AH closes.*

## Auctioneer integration

- Isolated in `Sources/Auctioneer.lua`, so the rest of the addon doesn't care which version of Auctioneer is installed.
- Target: the **Auctioneer (Forever)** CurseForge project. We need to work out its API: market value, per-stat-module values, last scan data. The Norganna-era API was `AucAdvanced.API.*` (e.g. a market value function and stat modules), but Forever's version may differ. **This is the biggest unknown on the addon side.** First task: install it and inspect.
- We **call** Auctioneer's API. We don't read its SavedVariables. That keeps us independent of its storage format.

## User-facing features (v1)

- Slash command: `/auctioniser` (alias `/aucz`), with subcommands `export`, `status` (what's been collected and how fresh), `help`.
- A chat message after export: "Auctioniser data ready. Type /reload, then upload `WTF/Account/<ACCOUNT>/SavedVariables/Auctioniser.lua` at <site URL>".
- No UI frames in v1.

## Distribution

The `addon/Auctioniser/` folder is zipped by CI and served from the site (see [web-app.md](web-app.md#build-and-deploy)). It may be published to CurseForge later.

## Testing

- Pure helpers (`ItemKey`, serialisation shaping) are written so they can be unit-tested outside the game (e.g. with `busted` and a Lua 5.1 interpreter, since WoW uses Lua 5.1). *Proposed.*
- In-game testing follows a manual checklist (bags/bank/mail/AH cases), kept in this doc once it exists.
- Real exported files, anonymised, become fixtures.
