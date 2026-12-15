# The Auctioniser website

> Status: **built: Import, Items, Recommendations and Local data pages**. Stack: [ADR-0005](decisions/0005-web-stack.md), UI library: [ADR-0008](decisions/0008-mantine-ui-library.md). Local data: [ADR-0006](decisions/0006-local-data-library.md).

## Constraints

- Static files only, served by GitHub Pages. No server code, no API of our own ([ADR-0001](decisions/0001-client-side-static-site.md)).
- Files are read in the browser with the File API and stored only in the browser.
- It must work on a page refresh at any URL. Pages has no rewrites, so use hash routing (`#/items`).
- **Desktop only.** No mobile layouts or touch work.
- **Function over form, but tidy.** Mantine components with a dark theme and gold accent. Style through component props. No elaborate custom design.

## Stack

| Concern | Choice |
|---|---|
| Language | TypeScript (strict) |
| Build / dev server | Vite |
| UI | React (function components + hooks) + **Mantine** (`core`, `hooks`, `dropzone`, `modals`) + Tabler icons |
| Styling | Mantine theme (`ui/theme.ts`, dark, gold primary) and component props. `ui/styles.css` only for WoW quality colours, money colours and numeric cells |
| Routing | Small hash router (hand-rolled, or a tiny library if needed) |
| Tests | Vitest (core tested in Node against `fixtures/`) |
| Storage | IndexedDB for the import library, `localStorage` for prefs |
| Lint / format | ESLint + Prettier |

## Pages (v1)

| Route | Purpose |
|---|---|
| `#/` Home / Import | What this is, **download the addon**, step-by-step instructions, "where is my file?" help, file drop zone (several files allowed), and a **"try it with sample data"** button that imports the fixtures. |
| `#/items` Items | Every item for the selected character, or all characters: name (quality colour), count per location and per character, vendor price, Auctionator price (lowest buyout) and its age, value of all copies, data age. Search, sort. *To come:* status (candidate / excluded + reason), **blacklist toggle per row.** |
| `#/recommend` Recommendations | For the selected character (and auction house, when there's data for the neutral one too): **strategy picker** with description, **settings form generated from the strategy's params** (saved per strategy, reset to defaults), gold / budget / planned / expected profit / scan age, the strategy's notes, and a results table (buy quantity, pay at most, cost, sell at, profit, return, confidence, warning badges). Click a row for the reasons, the numbers and the listings to buy. Over-budget results are hidden behind a switch. If the strategy needs a full scan and there isn't one, it explains how to get one. *To come:* blacklist toggle per row. |
| `#/data` Local data | The **import library** (see below): stored files, their details, download/export/delete/clear. |
| `#/settings` Settings | Blacklist management, export/import prefs. *(Not built yet.)* |

## Local data (import library)

Every uploaded file is kept as an *import record* in IndexedDB ([ADR-0006](decisions/0006-local-data-library.md)):

```ts
interface ImportRecord {
  id: string;                    // random UUID
  fileName: string;
  sizeBytes: number;
  importedAt: number;            // when uploaded (Unix seconds)
  contentHash: string;           // SHA-256 of rawText, to skip re-uploads of the same file
  rawText: string;               // the original file, byte-for-byte as text
  summary: {                     // read at upload time, for listing without re-parsing
    schemaVersion: number;
    addonVersion: string;
    exportedAt: number;
    characters: { key: string; name: string; realm: string; updatedAt: number }[];
    itemCount: number;
    marketServerKeys: string[];
  };
}
```

The **Local data** page shows:

- A table of import records: file name, size, uploaded, exported, addon/schema version, characters, and **status**: *in use* (contributes the newest data for at least one character/location), *superseded* (everything in it is older than another file), or *error* (no longer parses, with the reason).
- Per record: **view details** (characters and per-location freshness, item and price counts), **download original** (exactly as uploaded), **delete**.
- Library-wide: **export everything** (one JSON backup with all records + prefs), **import backup**, **clear superseded files**, **clear all data** (with confirmation; option to keep prefs).
- Total storage used, from `navigator.storage.estimate()`.

## Multiple characters

- The merged dataset holds every character from every stored file. Merge rules are in ADR-0006.
- A **character selector** (in the header) picks the active character for Items and Recommendations. "All characters" is also available for Items.
- Recommendations are made **for the active character** (the one who'll be at the AH), but strategies see account-wide holdings: e.g. "you also have 200 on Bankalt", or "stack with the 15 on your alt before posting". See [recommendation-engine.md](recommendation-engine.md#multiple-characters).
- Stale data is shown, not hidden: each character/location shows how old its data is.

## App state

```ts
interface AppState {
  library: ImportRecord[];                  // persisted (IndexedDB)
  prefs: UserPrefs;                         // persisted (localStorage)
  activeCharacter: CharacterKey | 'all';    // persisted in prefs
  // also in prefs: strategyId, strategyParams (per strategy, only changed values), auctionHouse
}

interface UserPrefs {
  prefsVersion: number;                     // prefs have their own migrations
  blacklist: BlacklistEntry[];              // { itemKey, scope: 'all' | CharacterKey, addedAt, note? }
  activeCharacter: CharacterKey | 'all' | null;
  strategyId: string;
  strategyParams: Record<string, Record<string, unknown>>;  // per strategy id
}
```

Derived data (parsed snapshots, merged dataset, candidates, exclusions, recommendations) is **computed** from `library + prefs` through the core pipeline and memoised. It's never persisted. Parsing is memoised per import record, so changing a setting doesn't re-parse files.

## Blacklist

- Keyed by `itemKey`. Default scope is all characters. Per-character scope is supported in the data model.
- Stored in prefs. Included in exports and backups.
- Implemented as a **filter** in `core/filters`. Blacklisted items show as "excluded: blacklisted" and never reach a strategy.
- Later: other per-item rules (minimum price, always keep N) as more filters.

## Import UX

1. Drop or select one or more files. Accept `.lua`, and be tolerant of anything else that parses.
2. For each file: parse → migrate → validate → summarise → store. Show clear messages:
   - "This doesn't look like an Auctioniser file" (no `AuctioniserDB`) → not stored
   - "Made by a newer addon version, please refresh" / "Made by an old addon, please update" → not stored
   - "Identical to a file you already uploaded" (same content hash) → not stored again
   - Warnings, not errors: no Auctionator prices, bank never opened, data older than N days
3. After importing, go to Items for the most recently updated character.

## Build and deploy

- `.github/workflows/deploy.yml` on push to `main`:
  1. Install, lint, test, build `web/` (Vite `base: '/auctioniser/'`).
  2. Zip `addon/Auctioniser/` into `dist/downloads/Auctioniser-<version>.zip` (version from the `.toc`) and write `dist/downloads/latest.json` (`{ version, file }`), which the site reads for the download button. *Until the addon exists, this step is skipped.*
  3. Deploy `dist/` with `actions/upload-pages-artifact` + `actions/deploy-pages`.
- Repo settings: Pages source = "GitHub Actions" (done). Default branch = `main`.
- Pull requests: lint + test + build only, no deploy.

## Item display

Item names in quality colours, no icons, so no external requests. Icons and tooltips from a third party (e.g. Wowhead) are an open question.
