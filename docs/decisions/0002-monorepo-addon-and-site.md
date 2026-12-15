# ADR-0002: Addon and site in one repository

- **Status:** Accepted
- **Date:** 2026-12-15

## Context

We develop both the in-game addon and the website. The addon must be downloadable from the site. The export format couples the two.

## Decision

Keep both in this repo: `addon/Auctioniser/` and `web/`, with shared `fixtures/` and `docs/`. CI zips the addon into the built site's `downloads/` folder on each deploy, and attaches it to GitHub Releases on tags.

## Alternatives considered

- **Separate repos:** cleaner ownership, but format changes would need coordinated PRs across repos, and the site would need to fetch addon builds from elsewhere.
- **Committing built zips:** pollutes history. CI builds them instead.

## Consequences

- One PR can change the format, the addon and the site together, with fixtures checked by tests.
- The site always offers the addon version that matches its own format support.
- CI has to handle two toolchains (Node for the site, optional Lua for addon tests).
