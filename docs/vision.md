# Vision

## Problem

Playing the Auction House well in *World of Warcraft: Forever* takes a lot of work: knowing what's worth selling, at what price, in what stack sizes, and what's better vendored. **Auctionator**, an existing addon, records Auction House prices but leaves the decisions to the player. Auctioniser turns the player's own items plus that market data into clear, explained recommendations.

## Goals

1. **Actionable recommendations.** For each sellable item: should I auction it, and if so how many, at what price, for how long? Each recommendation says *why*.
2. **More than one way to recommend.** We don't know the best strategy yet, so the system supports many. The user can pick one, tune its settings, and later compare them.
3. **Private and serverless.** Everything runs in the browser on a static GitHub Pages site. No accounts, no uploads to a server.
4. **Low friction.** Install the addon, log in, `/reload`, upload one file, done.
5. **Built to grow.** New data sources, strategies, filters and views should be cheap to add (see [architecture.md](architecture.md)).

## Non-goals (for now)

- **Automating actions in game.** Blizzard's rules and the addon API limit automation. The site advises; the player acts. (A later addon feature *could* help the player post the recommended auctions, within the rules. Not in scope yet.)
- **Running our own price database or scraping.** Market data comes from the player's own Auctionator scans.
- **Live sync with the game.** It's a snapshot: export, upload, act.
- **Accounts, cloud storage, sharing between users.**
- **Mobile.** Desktop only.
- **Visual polish.** Function over form: plain, clear, practical UI.

## Core user flow (v1)

```
┌──────────────┐   ┌───────────────┐   ┌──────────────────┐   ┌─────────────────────────┐
│ 1. Get addon │ → │ 2. Play/scan  │ → │ 3. Export        │ → │ 4. Upload on site       │
│ download zip │   │ Auctionator   │   │ /reload or log   │   │ pick SavedVariables file│
│ from site    │   │ AH scan       │   │ out → file saved │   │                         │
└──────────────┘   └───────────────┘   └──────────────────┘   └────────────┬────────────┘
                                                                           ↓
                    ┌──────────────────────────────────────────────────────────────────┐
                    │ 5. Review                                                         │
                    │  • See all items (bags, bank, …) with market data                 │
                    │  • Choose a recommendation strategy and tweak its settings        │
                    │  • See recommendations: action, quantity, price, duration, profit │
                    │  • Blacklist items you never want to sell (remembered locally)    │
                    │  • Uploads are kept locally: all characters, across WoW accounts; │
                    │    view, download, export or clear them on the Local data page    │
                    └──────────────────────────────────────────────────────────────────┘
                                                                           ↓
                                              6. Go back in game and post the auctions
```

Details for each step are in [addon.md](addon.md) (steps 1–3) and [web-app.md](web-app.md) (steps 4–5).

## Success looks like

- A first-time user goes from landing page to seeing recommendations in under five minutes.
- Adding a new recommendation strategy means writing one self-contained module plus its tests. No UI or pipeline changes.
- A file exported by an older addon version still loads after the site is updated.
