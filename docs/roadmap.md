# Roadmap

Phases are ordered by dependency. Items inside a phase can be done in parallel. Tick things off as they land, and add or reshuffle freely. This is a plan, not a promise.

## Phase 0: Planning (mostly done)

- [x] Repo docs structure, `CLAUDE.md`, architecture, initial ADRs
- [x] Web stack chosen ([ADR-0005](decisions/0005-web-stack.md)). Local data library and multi-character design ([ADR-0006](decisions/0006-local-data-library.md))
- [ ] Owner reviews docs and answers the high-priority [open questions](open-questions.md)
- [ ] Accept or adjust ADR-0003 (export via SavedVariables)

## Phase 1: Walking skeleton (site), built, awaiting first deploy

Goal: upload a hand-written fixture and see a table of items on the live Pages site.

- [x] Scaffold `web/` (Vite + TS + chosen UI framework, Vitest, ESLint/Prettier)
- [x] `fixtures/export-v1-basic.lua`: hand-written to match [export-format.md](export-format.md)
- [x] `core/import`: Lua SavedVariables parser (subset) + tests
- [x] `core/schema`: v1 types, validation, migration framework (even with one version)
- [x] `core/model`: normalisation to `Snapshot`
- [x] `core/merge`: merge Snapshots into a `Dataset` (newest per character/location, provenance)
- [x] `core/persistence`: import library in IndexedDB
- [x] UI: import page (several files), character selector, basic items table
- [x] UI: Local data page: list, details, download original, delete, clear all
- [x] CI: lint/test/build on PRs. Deploy to Pages on `main` (`.github/workflows/site.yml`)
- [ ] First successful deploy to Pages (needs this work merged to `main`)
- [x] Fill in the **Commands** section of `CLAUDE.md`

## Phase 2: Addon MVP: written and tested in a simulated client, needs in-game testing

Goal: a real exported file from the game loads on the site.

- [x] Investigate the Forever client: interface version, container/item APIs (AH API style still unverified)
- [x] Price source: switched from Auctioneer to **Auctionator** ([ADR-0007](decisions/0007-auctionator-price-source.md)), using `Auctionator.API.v1`
- [x] Addon skeleton: TOC, core, slash commands, SavedVariables envelope
- [x] Collectors: character, bags, item info
- [x] Source: Auctionator prices (lowest buyout, age, exact flag)
- [x] Collectors: bank, mail, own auctions
- [x] CI: zip the addon into the site's `downloads/`. Download button on the site
- [x] Simulated-client tests (`addon/tests/`) with a generated fixture checked by both addon and site tests
- [ ] Run the [in-game test checklist](addon.md#in-game-test-checklist) on a real Forever client
- [ ] Anonymised real export added to `fixtures/`
- [ ] Auctionator price history, if its API exposes it

## Phase 3: Recommendations

- [ ] `core/pricing`: deposit, AH cut, money formatting (constants checked against Forever)
- [ ] `core/recommend`: interfaces, registry, param-spec → form generator
- [ ] Starter strategies: `baseline-market-value`, `undercut-lowest`
- [ ] UI: strategy picker, settings form, recommendations table with reasons and totals

## Phase 4: Blacklist and persistence

- [ ] `core/filters`: filter framework, soulbound filter, blacklist filter
- [ ] `core/persistence`: prefs in localStorage (versioned)
- [ ] UI: blacklist toggles in Items and Recommendations, Settings page
- [x] Local data: export everything / import backup (files + prefs), clear superseded files

## Later / ideas backlog

- Cross-character advice: transfers to the posting character, account-wide posting plans
- Strategy compare mode. Strategy composition (selector + pricer)
- Real, considered strategies (needs a strategy-thinking session)
- Per-item rules: min price, always keep N, preferred stack size
- Crafting / disenchanting / reselling recommendations
- Sales history and actual-vs-expected tracking
- Copy/paste export string alternative to file upload
- In-game helper to post the recommended auctions (within Blizzard's rules)
- Item icons/tooltips (pending the external-requests decision)
- Publish the addon on CurseForge
