# Architecture

> Status: **draft**. The structure is settled in principle. Tech choices marked *proposed* are still open (see [open-questions.md](open-questions.md)).

## System overview

```
            IN GAME (WoW: Forever client)                     IN BROWSER (GitHub Pages, static)
 ┌───────────────────────────────────────────┐        ┌───────────────────────────────────────────────┐
 │  Auctioneer addon (third party)           │        │  Auctioniser web app                          │
 │    market values, scan data               │        │                                               │
 │           │ (Lua API calls)               │        │  Import ─► Migrate ─► Normalise ─► Filter ─►  │
 │           ▼                               │  file  │  Recommend ─► Present                         │
 │  Auctioniser addon (ours)                 │ upload │      ▲            ▲             ▲             │
 │    collects inventory + item info +       │ ─────► │      │            │             │             │
 │    market data → AuctioniserDB table      │        │  schema/      filters      strategies         │
 │           │                               │        │  migrations   (blacklist…)  (pluggable)       │
 │           ▼  (on logout or /reload)       │        │                                               │
 │  WTF/.../SavedVariables/Auctioniser.lua   │        │  Local persistence: blacklist, settings,      │
 └───────────────────────────────────────────┘        │  last snapshot (localStorage / IndexedDB)     │
                                                      └───────────────────────────────────────────────┘
```

The **export file** is the only contract between the two halves. It is specified in [export-format.md](export-format.md) and pinned down by sample files in `fixtures/`.

## Repository layout (planned)

```
/
├── CLAUDE.md                  # entry point for contributors and Claude
├── README.md
├── docs/                      # plans, specs, decisions (this folder)
│   └── decisions/             # ADRs
├── fixtures/                  # sample export files: the addon↔site contract
│   └── export-v1-basic.lua
├── addon/
│   └── Auctioniser/           # exactly what goes into Interface/AddOns/Auctioniser
│       ├── Auctioniser.toc
│       └── *.lua
├── web/                       # the site (proposed: TypeScript + Vite)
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
├── import/        Read the uploaded file; parse Lua SavedVariables into plain JS data.
├── schema/        Raw export types for each schemaVersion; validation; migrations vN → vN+1.
├── model/         Normalised domain model used by everything downstream (Snapshot, Character,
│                  Item, ItemStack, MarketData, …). Independent of the raw file layout.
├── pricing/       Shared AH maths: deposit, AH cut, undercut helpers, money formatting.
├── filters/       Composable filters that decide which items are candidates (blacklist,
│                  soulbound, min value, …).
├── recommend/     Engine, strategy registry, and strategies/ (one folder per strategy).
└── persistence/   Typed storage for user prefs (blacklist, chosen strategy, params) and the
                   last imported snapshot. Behind an interface so the backend can change.

web/src/ui/
├── app state      Holds the snapshot, user prefs, chosen strategy; runs the pipeline.
├── pages/         Import, Items, Recommendations, Settings, …
└── components/    Tables, item cells, money display, strategy picker, auto-generated
                   param forms, …
```

### Why this split

- Strategies, parsing and pricing can be unit-tested against fixtures with no browser.
- The UI framework is replaceable. It's only a shell.
- Heavy computation can later move into a Web Worker without touching strategy code.

## The processing pipeline

Every upload, and every settings change, runs the same pure pipeline:

| Stage | Input → Output | Lives in | Extension point |
|---|---|---|---|
| **Import** | `File` → raw JS object | `core/import` | New input formats (e.g. paste a string) |
| **Migrate** | raw (any version) → raw (latest version) | `core/schema` | One migration per version bump |
| **Normalise** | raw latest → `Snapshot` | `core/model` | New data in the format → new model fields |
| **Filter** | `Snapshot` + prefs → candidate items + excluded items (with reasons) | `core/filters` | Add a `Filter` |
| **Recommend** | candidates + strategy + params → `Recommendation[]` | `core/recommend` | Add a `Strategy` |
| **Present** | snapshot + recommendations → views | `ui/` | Add a page/view/column |

Rules:
- Each stage is a **pure function** of its inputs. No hidden state, so the result is reproducible and testable.
- Excluded items are **kept, with a reason** (e.g. "blacklisted", "soulbound"), so the UI can show why something isn't recommended.
- **Blacklisting is a filter**, applied before any strategy runs. Strategies never need to know about it.

## Extension points (how to add things)

| To add… | Do this | Touches |
|---|---|---|
| A recommendation strategy | Implement `RecommendationStrategy`, register it | `core/recommend/strategies/<id>/` only |
| A filter (e.g. "never sell below X") | Implement `Filter`, register it | `core/filters/` (+ a setting in UI if user-facing) |
| New data from the addon | Collect in addon → bump schema → migration → model field | addon, `export-format.md`, `core/schema`, `core/model`, fixtures |
| Another market data source (not Auctioneer) | Addon collector writes under `market.sources.<id>`. Strategies read through the model's `MarketData` | addon, model |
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
- **Privacy.** No analytics or third-party requests by default. Any external call (e.g. icons from a CDN) is an explicit decision (see open questions).
- **Versioning.** The addon version, the export `schemaVersion` and the site version are separate. Only `schemaVersion` is part of the contract.
