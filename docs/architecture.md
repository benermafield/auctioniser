# Architecture

> Status: **draft**. The structure is settled in principle. Stack: [ADR-0005](decisions/0005-web-stack.md). Local data and merging: [ADR-0006](decisions/0006-local-data-library.md).

## System overview

```
            IN GAME (WoW: Forever client)                     IN BROWSER (GitHub Pages, static)
 ┌───────────────────────────────────────────┐        ┌───────────────────────────────────────────────┐
 │  Auctionator addon (third party)          │        │  Auctioniser web app                          │
 │    prices, daily history, full scans      │        │                                               │
 │           │ (Lua API calls)               │        │  Import ─► Migrate ─► Normalise ─► Filter ─►  │
 │           ▼                               │  file  │  Recommend ─► Present                         │
 │  Auctioniser addon (ours)                 │ upload │  (each stored file) ─► Merge ─► …            │
 │    collects inventory + item info +       │ ─────► │      ▲            ▲             ▲             │
 │    market data → AuctioniserDB table      │        │  schema/      filters      strategies         │
 │           │                               │        │  migrations   (blacklist…)  (pluggable)       │
 │           ▼  (on logout or /reload)       │        │                                               │
 │  WTF/.../SavedVariables/Auctioniser.lua   │        │  Local library: every uploaded file (IndexedDB)│
 └───────────────────────────────────────────┘        │  + prefs: blacklist, strategy (localStorage)  │
                                                      └───────────────────────────────────────────────┘
```

The **export file** is the main contract between the two halves. It is specified in [export-format.md](export-format.md) and pinned down by sample files in `fixtures/`.

Since [ADR-0010](decisions/0010-in-game-recommendations.md), the addon also gives recommendations itself, in a simple panel at the Auction House, and can buy them (one click per purchase). That makes two more contracts:

- **Strategies exist twice**: in TypeScript (`web/src/core/recommend/strategies/`) and as a Lua 5.1 port (`addon/Auctioniser/Recommend/`). `fixtures/strategy-parity.lua` holds the TypeScript results on shared cases. The site's tests regenerate and compare it, and the addon's tests check the Lua gets the same results. See [the parity section](recommendation-engine.md#in-game-port-and-parity).
- **Settings flow site → addon** as a pasted settings string (`AUC1:flipping:reservePercent=25`), specified in [export-format.md](export-format.md#settings-string-site--addon). The site stays the place to tune them.

```
 site: Recommendations ─ "Copy to addon" ─► AUC1:<strategy>:<k=v,…> ─ paste ─► addon panel ─► AuctioniserDB.settings
 web/…/strategies (TS) ─ npm run parity:update ─► fixtures/strategy-parity.lua ◄─ checked by ─ addon/tests (Lua)
```

## Repository layout (planned)

```
/
├── CLAUDE.md                  # entry point for contributors and Claude
├── README.md
├── docs/                      # plans, specs, decisions (this folder)
│   └── decisions/             # ADRs
├── fixtures/                  # sample export files: the addon↔site contract
│   ├── export-v1-*.lua
│   └── strategy-parity.lua    # generated: TS strategy results the Lua port must match
├── addon/
│   ├── Auctioniser/           # exactly what goes into Interface/AddOns/Auctioniser
│   │   ├── Auctioniser.toc
│   │   ├── *.lua, Collectors/, Sources/   # gathering data
│   │   ├── Recommend/         # Lua port of the strategies (engine, stats, input, strategies/)
│   │   └── UI/                # in-game panel and buying
│   └── tests/                 # simulated client, parity and panel tests
├── web/                       # the site (TypeScript + Vite + React)
│   ├── src/
│   │   ├── core/              # pure logic, NO UI imports (see below)
│   │   └── ui/                # components, pages, app state
│   └── public/
└── .github/workflows/         # build site, zip addon, deploy to Pages
```

## Web app: layers and module boundaries

The site has a **core** (pure TypeScript, no DOM, no UI framework) and a **UI** shell around it. The dependency rule: `ui → core`, never `core → ui`.

```
web/src/core/
├── import/        Lua SavedVariables parser; loadExport() (parse → envelope check → migrate →
│                  normalise); createImportRecord() (summary + content hash).
├── schema/        Version constants and migrations vN → vN+1; Reader helpers that validate
│                  untrusted parsed data and collect issues instead of throwing.
├── model/         Normalised domain model used by everything downstream (Snapshot, Character,
│                  ItemInfo, ItemStack, MarketData, …) and the normaliser that builds it,
│                  validating as it goes. Independent of the raw file layout.
├── merge/         Combines the Snapshots of all stored files into one Dataset: newest data per
│                  character and location wins, with provenance (ADR-0006). libraryView turns
│                  stored records into dataset + per-file status (in use / superseded / error).
├── views/         Pure derivations for UI tables (e.g. item rows with per-location and
│                  per-character counts). Testable without React.
├── format/        Money (copper → g/s/c), dates, ages, byte sizes.
├── pricing/       Shared AH rules and maths: AH cut (faction / neutral), durations, deposits.
├── market/        Market statistics: market value, volatility, listing volume from price history.
├── filters/       Composable filters that decide which items are candidates (blacklist,
│                  soulbound, min value, …).
├── recommend/     Types, strategy input (market view per AH, holdings), params, registry, and
│                  strategies/ (one folder per strategy, each with a README and tests).
└── persistence/   Typed storage: the import library (original files + metadata, IndexedDB) and
                   user prefs (blacklist, strategy, params). Behind interfaces so tests can use
                   in-memory versions.

web/src/ui/
├── state/         AppData context: the import library, user prefs; runs the pipeline.
├── pages/         Import, Items, Recommendations, Local data, Settings, …
└── components/    Tables, item cells, money display, strategy picker, auto-generated
                   param forms, …
```

### Why this split

- Strategies, parsing and pricing can be unit-tested against fixtures with no browser.
- The UI framework is replaceable. It's only a shell.
- Heavy computation can later move into a Web Worker without touching strategy code.

## The processing pipeline

Every upload, deletion, and settings change re-runs the same pure pipeline over **all stored files**:

| Stage | Input → Output | Lives in | Extension point |
|---|---|---|---|
| **Import** | `File` → raw JS object | `core/import` | New input formats (e.g. paste a string) |
| **Migrate** | raw (any version) → raw (latest version) | `core/schema` | One migration per version bump |
| **Normalise** | raw latest → `Snapshot` (one per file) | `core/model` | New data in the format → new model fields |
| **Merge** | `Snapshot[]` → `Dataset` (all characters, newest data wins, with provenance) | `core/merge` | New merge rules for new data types |
| **Filter** | `Dataset` + prefs → candidate items + excluded items (with reasons) | `core/filters` | Add a `Filter` |
| **Recommend** | candidates + strategy + params → `Recommendation[]` | `core/recommend` | Add a `Strategy` |
| **Present** | dataset + recommendations → views | `ui/` | Add a page/view/column |

Rules:
- Each stage is a **pure function** of its inputs. No hidden state, so the result is reproducible and testable.
- Excluded items are **kept, with a reason** (e.g. "blacklisted", "soulbound"), so the UI can show why something isn't recommended.
- **Blacklisting is a filter**, applied before any strategy runs. Strategies never need to know about it.

## Extension points (how to add things)

| To add… | Do this | Touches |
|---|---|---|
| A recommendation strategy | Implement `RecommendationStrategy`, register it. To offer it in game too: port it to `addon/Auctioniser/Recommend/Strategies/`, add parity cases, `npm run parity:update` | `core/recommend/strategies/<id>/` (+ the Lua port and parity cases) |
| A filter (e.g. "never sell below X") | Implement `Filter`, register it | `core/filters/` (+ a setting in UI if user-facing) |
| New data from the addon | Collect in addon → bump schema → migration → model field | addon, `export-format.md`, `core/schema`, `core/model`, fixtures |
| Another price source (besides Auctionator) | Addon `Sources/<id>.lua` writes under `market.<id>`. Add `<id>` to `MARKET_SOURCES`. Strategies read through the model's `MarketData` | addon, export spec, model |
| A new page/view | New page under `ui/pages`, reading existing app state | `ui/` only |

## Hosting and distribution

- A GitHub Actions workflow on `main` builds `web/`, zips `addon/Auctioniser/` into `downloads/Auctioniser-<version>.zip` inside the site output, and deploys to GitHub Pages. The site links to that zip.
- Tagged releases also attach the zip to a GitHub Release, for anyone who prefers that.
- Expected URL: `https://benermafield.github.io/auctioniser/`. The Vite `base` must be `/auctioniser/`. Use hash routing or a single page, because Pages has no server-side rewrites.

See [web-app.md](web-app.md#build-and-deploy) for details.

## Cross-cutting concerns

- **Money** is always an integer number of **copper** in code. Format it as g/s/c only in the UI.
- **Item identity.** Items are keyed by an `itemKey` string, not a bare item ID, because random-suffix items ("…of the Bear") with the same ID are different on the AH. See [export-format.md](export-format.md#item-identity).
- **Time** is stored as Unix seconds (what the game's `time()` gives).
- **Multiple characters.** The dataset holds every character the user has uploaded, across WoW accounts. Views and recommendations work on one character at a time by default, but can see what the others hold.
- **Market data is per realm/AH.** Prices from different realms are never mixed.
- **Desktop only.** No mobile layouts.
- **Privacy.** No analytics or third-party requests by default. Any external call (e.g. icons from a CDN) is an explicit decision (see open questions).
- **Versioning.** The addon version, the export `schemaVersion` and the site version are separate. Only `schemaVersion` is part of the contract.
