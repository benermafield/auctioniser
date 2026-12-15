# CLAUDE.md

Guidance for Claude (and humans) working in this repository. Read this first, then the doc it points you to for the task at hand.

## What this project is

**Auctioniser** helps *World of Warcraft: Forever* players decide what to sell on the Auction House, and at what price.

It has two parts that live in this one repo:

1. **The Auctioniser addon** (Lua, runs inside the game). It collects the player's items plus Auction House prices from the existing **Auctionator** addon, and writes it all to a file in our own format.
2. **The Auctioniser website** (static, client-side only, hosted on GitHub Pages). The player uploads that file. The site keeps uploads locally and merges every character the player has uploaded. It shows their items, recommends what to auction and how, and lets them blacklist items they never want to sell. The addon is also downloaded from this site.

## Current status

**Phase 3: recommendations.** The site imports export files, stores them locally, merges characters, and shows items, stored files and recommendations. The first strategies are **flipping** and vendor flip. The addon (v0.4.0) collects bags, bank, mail, own auctions, Auctionator prices and price history, and every listing from Auctionator's Full Scan. It also has a simple in-game recommendations panel (`/aucz`) running Lua ports of the strategies, with one-click buying. Settings are tuned on the site and pasted in ([ADR-0010](docs/decisions/0010-in-game-recommendations.md)). It's tested in a simulated client but **not yet in the real game**. See [docs/roadmap.md](docs/roadmap.md) and [docs/open-questions.md](docs/open-questions.md).

## Documentation map

| Doc | Read it when… |
|---|---|
| [docs/vision.md](docs/vision.md) | You need the goals, non-goals, and the user flow |
| [docs/architecture.md](docs/architecture.md) | You're touching anything structural: how the parts fit, module boundaries, extension points |
| [docs/export-format.md](docs/export-format.md) | You're changing what the addon writes or how the site reads it |
| [docs/addon.md](docs/addon.md) | You're working on the in-game addon |
| [docs/web-app.md](docs/web-app.md) | You're working on the site: UI, state, persistence, build/deploy |
| [docs/recommendation-engine.md](docs/recommendation-engine.md) | You're adding or changing a recommendation strategy |
| [docs/roadmap.md](docs/roadmap.md) | You need to know what's next |
| [docs/open-questions.md](docs/open-questions.md) | Before you assume an answer to something undecided |
| [docs/decisions/](docs/decisions/) | You need to know *why* something is the way it is |
| [docs/glossary.md](docs/glossary.md) | A term is unclear |

## Hard constraints (do not break without an accepted ADR)

- **No backend.** The site is static files on GitHub Pages. All processing happens in the user's browser. The user's data never leaves their machine. ([ADR-0001](docs/decisions/0001-client-side-static-site.md))
- **One repo for addon + site.** ([ADR-0002](docs/decisions/0002-monorepo-addon-and-site.md))
- **Recommendation strategies are pluggable.** New ways of recommending are added as new strategies behind a common interface, never by special-casing the UI or the pipeline. ([ADR-0004](docs/decisions/0004-pluggable-recommendation-strategies.md))
- **Uploaded files are kept locally and merged.** Original files go in IndexedDB. The working dataset is always re-derived from them, never stored. ([ADR-0006](docs/decisions/0006-local-data-library.md))
- **Desktop only, function over form.** React + TypeScript + Vite, with **Mantine** for UI components (dark theme, styled through component props). Keep styling simple and dependencies few. ([ADR-0005](docs/decisions/0005-web-stack.md), [ADR-0008](docs/decisions/0008-mantine-ui-library.md))
- **The export format is versioned.** Every file carries a `schemaVersion`. The site must keep reading older versions through migrations. ([docs/export-format.md](docs/export-format.md))
- **WoW addons cannot write arbitrary files or make network requests.** Their only output is *SavedVariables*, which the game writes to disk on logout or `/reload`. Design around that. ([ADR-0003](docs/decisions/0003-export-via-savedvariables.md))

## Working agreements

- **Docs are the source of truth for plans.** When a change alters something a doc describes, update that doc in the same commit. If a doc and the code disagree, the mismatch is a bug: fix one or the other, don't leave it.
- **Record significant decisions as ADRs** in `docs/decisions/` (see the [template](docs/decisions/0000-template.md)). Significant means hard to reverse, affects several modules, or picks between real alternatives. Don't quietly reverse an *Accepted* ADR: write a new one that supersedes it.
- **"Proposed" means not yet confirmed by the project owner.** You may build on a proposed decision, but say so. If the work would be expensive to undo, ask first.
- **Answer open questions in [docs/open-questions.md](docs/open-questions.md)** when they're resolved, and link to where the answer now lives.
- **Keep core logic UI-free.** Parsing, the domain model, pricing maths, filtering and recommendation code must not import UI code. That keeps it testable and lets the UI change freely. ([docs/architecture.md](docs/architecture.md))
- **Export format changes are three-part:** bump `schemaVersion`, add a migration in the site, and update both the spec and the sample fixtures.
- **Strategies run on both sides.** A strategy that also runs in the addon is changed in TypeScript and Lua together, kept in step by `fixtures/strategy-parity.lua` ([recommendation-engine.md](docs/recommendation-engine.md#in-game-port-and-parity)).
- **Fixtures first.** Sample export files in `fixtures/` are the contract between addon and site. Site tests run against them. Addon output should match them.
- **Spelling:** British English in docs and UI text (organise, colour, …). Code identifiers follow normal language conventions.

## Commands

Site (run in `web/`, Node 22+):

| Command | What it does |
|---|---|
| `npm ci` | Install dependencies |
| `npm run dev` | Dev server at http://localhost:5173/auctioniser/ |
| `npm test` | Unit tests (Vitest, core logic against `fixtures/`) |
| `npm run lint` | ESLint + Prettier check (`npm run format` to fix formatting) |
| `npm run typecheck` | TypeScript check |
| `npm run build` | Typecheck + production build to `web/dist` |
| `npm run parity:update` | Regenerate `fixtures/strategy-parity.lua` from the TypeScript strategies (then make the Lua match) |

Before committing site changes, run `npm run lint && npm run typecheck && npm test`. CI (`.github/workflows/site.yml`) runs the same checks plus a build on every PR, and deploys to GitHub Pages on `main`.

Addon (run from the repo root, needs `lua5.1`; in cloud sessions `apt-get install -y lua5.1`):

| Command | What it does |
|---|---|
| `lua5.1 addon/tests/run.lua` | Addon tests in a simulated WoW client; also checks `fixtures/export-v1-addon-sim.lua` is current |
| `lua5.1 addon/tests/run.lua --update` | Regenerate that fixture after an intended change (review the diff, then run the site tests too) |
| `scripts/package-addon.sh <out-dir>` | Zip the addon + write `latest.json` (CI does this on deploy) |

The addon must stay Lua 5.1 (no `goto`, `//`, bitwise operators). Release a new addon version by bumping `## Version:` in `addon/Auctioniser/Auctioniser.toc`.

**Cloud sessions:** if `npm install` hangs or can't resolve `registry.npmjs.org`, run it with `npm_config_noproxy=localhost NO_PROXY=localhost no_proxy=localhost` so npm goes through the session proxy.

## Git

- `main` is the default branch. Every push to `main` deploys the site to GitHub Pages.
- **Work only on `main`: commit and push straight to it. No other branches, no pull requests**, unless the owner says otherwise.
- Because `main` deploys immediately, run the checks (see Commands) before every push: site checks if `web/` changed, addon tests if `addon/` or `fixtures/` changed.
