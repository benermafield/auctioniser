# ADR-0001: Client-side static site on GitHub Pages

- **Status:** Accepted
- **Date:** 2026-12-15

## Context

The owner wants the site to run purely client-side and be hosted on GitHub Pages. Users upload game data that's personal to them.

## Decision

The website is a static single-page app. All parsing, analysis and recommendation runs in the browser. There is no backend, database or account system. User data and preferences stay in the browser (localStorage / IndexedDB).

## Alternatives considered

- **A backend (API + DB):** would allow shared price data, accounts and sync, but costs money and ops effort, and takes custody of user data. Not wanted.

## Consequences

- Free hosting, no ops, strong privacy story.
- Everything has to be computable in the browser from the uploaded file. Fine at the data sizes expected (one account's items + prices).
- No cross-user features (shared prices, cloud sync) without revisiting this ADR.
- Routing must work without server rewrites (hash routing or a single page).
- Prefs are per browser. Offer export/import of prefs as JSON.
