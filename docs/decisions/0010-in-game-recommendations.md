# ADR-0010: In-game recommendations alongside the site

- **Status:** Accepted
- **Date:** 2026-12-15

## Context

Flipping advice goes stale quickly. Listings change by the minute, and the website only sees them after a `/reload`, an upload and a page refresh. By then the cheap listings may be gone. Players also want to act on advice while standing at the Auction House, not by switching between the game and a browser.

The site was built to do all the thinking ([vision](../vision.md), [ADR-0004](0004-pluggable-recommendation-strategies.md)). The addon only gathered facts, and the vision listed automating actions in game as a non-goal.

## Decision

We take a hybrid approach: the addon gets a simple recommendations panel, and the website stays the place for deeper analysis and tuning.

1. **Strategies exist in both TypeScript (site) and Lua 5.1 (addon).** The Lua code is a port, kept deliberately close to the TypeScript: the same arithmetic order, the same rounding, and the same tie-breaking when sorting. The Lua side is pluggable in the same way: a registry of strategy tables, each with an `id`, a parameter spec and `Run(input, params)`.
2. **Shared fixtures keep the two in step.**
   - The site's tests run the TypeScript strategies on a list of parity cases (sample exports × settings) and write the results to `fixtures/strategy-parity.lua`.
   - The addon's tests run the Lua port on the same cases and compare: the same items in the same order, the same quantities, prices and reason codes, and money within 1 copper.
   - The parameter specs (keys, defaults, ranges, options) and the decoding of settings strings are compared too.
   - If either side drifts, one of the two test suites fails.
3. **The site stays the source of settings.**
   - The Recommendations page has a **Copy to addon** button. It produces a short, versioned settings string with the non-default values only, for example `AUC1:flipping:reservePercent=25,minProfit=20000` ([format](../export-format.md#settings-string-site--addon)).
   - The player pastes it into the panel's multi-line settings box. It goes there, not into chat, because chat input is limited to 255 characters.
   - The addon validates and clamps the values against the same ranges as the site, and stores them per account in `AuctioniserDB.settings`.
   - The addon has no settings editor of its own.
4. **The addon UI is deliberately simple.** It is built from basic frames and long-standing templates (`UIPanelButtonTemplate`, `UIPanelCloseButton`, `BackdropTemplate`), with its own rows, a mouse-wheel and `Slider` scroll, and buttons that cycle through choices instead of dropdowns. There is no ScrollBox and there are no libraries, following what other WoW: Forever addons are known to use.
5. **Buying happens only on a real click, one purchase at a time, with the price checked first.**
   - Before each purchase the live listings are searched again. Only listings at or below the recommendation's "pay at most" price are used, and never more than the recommended quantity.
   - **Stackable goods** take two clicks: lock the price, then confirm. If the locked total is higher than the check showed, the lock is cancelled.
   - **Single auctions** are bought with `PlaceBid`, one per click.
   - Posting the bought items is a later stage.
6. Heavy work (decoding a scan of thousands of items, running a strategy) runs in a coroutine and is spread over frames.

## Alternatives considered

- **Site only:** the advice is stale by the time it's read, and it can't help at the moment of buying.
- **Addon only:** we would give up the site's analysis, its comfortable settings UI and its multi-character view, and Lua is a poor place for a rich UI.
- **Generate the Lua from the TypeScript (transpile):** the generated code is hard to read and debug in game, and it brings a build step and toolchain we don't want. A hand port checked by shared fixtures is simpler.
- **One shared implementation through a WebAssembly or Lua runtime in the browser:** heavy, and it changes the web stack ([ADR-0005](0005-web-stack.md)) for little gain.
- **Settings typed into chat (`/aucz set ...`):** chat input is capped at 255 characters, and typing is error-prone. Pasting is better.
- **Automatic buying:** against Blizzard's rules (purchases need a hardware event), and unsafe.

## Consequences

- Every strategy change is made twice. The parity file makes that hard to forget:
  1. Change the TypeScript.
  2. Run `npm run parity:update` in `web/`.
  3. Change the Lua until `lua5.1 addon/tests/run.lua` passes.

  New strategies may start as site-only. The addon's panel only lists the strategies it has.
- The addon no longer "only gathers facts": it gives advice and can buy, within the rules above. The vision's non-goal about automation is narrowed: the addon helps, and the player still clicks for every purchase.
- The export file gains an optional `settings` section, which the site ignores. Settings strings carry their own version (`AUC1`).
- Buying uses `C_AuctionHouse` search and purchase calls. They mirror another Forever addon (AuctionatorSniperBuyout) and still need confirming in game ([open questions](../open-questions.md)).
