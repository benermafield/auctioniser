# The Auctioniser website

> Status: **planning**. Stack choices are *proposed* ([ADR-0005](decisions/0005-web-stack.md)).

## Constraints

- Static files only, served by GitHub Pages. No server code, no API of our own ([ADR-0001](decisions/0001-client-side-static-site.md)).
- The user's file is read in the browser with the File API and never uploaded anywhere.
- It must work on a page refresh at any URL. Pages has no rewrites, so use hash routing (`#/items`) or a single-page layout.

## Proposed stack

| Concern | Choice | Why |
|---|---|---|
| Language | TypeScript (strict) | Typed domain model and strategy interface |
| Build | Vite | Simple static builds, fast dev server, easy `base` path for Pages |
| UI framework | React (*proposed*. Svelte or Preact are fine alternatives) | Familiar, big ecosystem (tables, forms). Swappable because core is UI-free |
| Tests | Vitest | Same config as Vite. Runs core tests in Node against fixtures |
| Storage | `localStorage` for small prefs, IndexedDB for the last snapshot | No server, persists between visits |
| Lint/format | ESLint + Prettier | Standard |

## Pages (v1)

| Route | Purpose |
|---|---|
| `#/` Home / Import | What this is, **download the addon**, step-by-step instructions, file drop zone. If a snapshot is saved, offer "continue with last upload". |
| `#/items` Items | Every item across locations: name (quality colour), count, location(s), vendor price, market value, last-seen data, status (candidate / excluded + reason). Search, sort, filter. **Blacklist toggle per row.** |
| `#/recommendations` Recommendations | **Strategy picker** + auto-generated **settings form**. Results table: item, action, stacks × size, bid/buyout, duration, expected net, confidence, reasons. Totals at the top. Blacklist toggle here too. |
| `#/settings` Settings | Manage the blacklist (list, remove, clear), export/import prefs as JSON, clear stored data. |

Items and recommendations may end up as one combined view with tabs. Decide during UI work. Both views read the same app state.

## App state

One store (e.g. React context + reducer, or a small store library) holds:

```ts
interface AppState {
  snapshot: Snapshot | null;                // normalised model from the last import
  importWarnings: Warning[];                // stale bank data, missing Auctioneer data, …
  activeCharacter: CharacterRef | 'all';
  prefs: UserPrefs;                         // persisted
}

interface UserPrefs {
  blacklist: BlacklistEntry[];              // { itemKey, scope: 'all' | CharacterRef, addedAt, note? }
  strategyId: string;
  strategyParams: Record<string, Record<string, unknown>>;  // per strategy id
  prefsVersion: number;                     // prefs have their own migrations too
}
```

Derived data (candidates, exclusions, recommendations) is **computed** from `snapshot + prefs` through the core pipeline and memoised. It's never stored. Changing a setting or toggling a blacklist entry re-runs the pipeline.

## Blacklist

- Keyed by `itemKey`. Default scope is all characters. Per-character scope is supported in the data model, and the UI for it may come later.
- Stored locally. Exportable and importable as JSON, so users can back it up or move it between browsers.
- Implemented as a **filter** in `core/filters`. Blacklisted items show up in the Items view as "excluded: blacklisted" and never reach a strategy.
- Later: other per-item rules (minimum price, always keep N) as more filters, in the same UI area.

## Import UX

1. Drop or select the file. Accept `.lua`, and be tolerant of anything else that parses.
2. Parse → migrate → validate → normalise, showing clear errors:
   - "This doesn't look like an Auctioniser file" (no `AuctioniserDB`)
   - "Made by a newer addon version, please refresh" / "Made by an old addon, please update"
   - Warnings, not errors: no Auctioneer data, bank never opened, data older than N days
3. Several characters in the file → character switcher (default: most recently updated).
4. Save the snapshot to IndexedDB so a refresh doesn't need a re-upload.

Include a "Where is my file?" helper with the path pattern for Windows and macOS.

## Build and deploy

- `.github/workflows/deploy.yml` on push to `main`:
  1. Install, lint, test (`web/`).
  2. Build the site with Vite (`base: '/auctioniser/'`).
  3. Zip `addon/Auctioniser/` into `dist/downloads/Auctioniser-<version>.zip` (version read from the `.toc`) and write `dist/downloads/latest.json` (`{ version, file }`). The site reads this to show the download button.
  4. Deploy `dist/` with the official Pages actions (`actions/upload-pages-artifact`, `actions/deploy-pages`).
- Repo settings: Pages source = "GitHub Actions". The repo is public, so Pages is available on the free plan.
- Pull requests: lint + test + build only, no deploy.

## Item display

v1 shows item names in quality colours with no icons, so it makes no external requests. Icons and tooltips from a third party (e.g. Wowhead) are an open question, because they send requests to that third party.
