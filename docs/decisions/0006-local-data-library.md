# ADR-0006: Local data library of uploaded files, merged across characters

- **Status:** Accepted
- **Date:** 2026-12-15

## Context

- The owner wants data stored locally, and wants the site to show the stored files, let the user download or export them, and clear them.
- The owner wants data for **all the user's characters** kept, so that, for example, items in alts' bags and banks can inform recommendations.
- One export file is account-wide (covers every character on that WoW account that ran the addon), but a player may have several WoW accounts (several files). Each file is also a snapshot in time. A newer upload should replace older data for the same character without losing other characters.

## Decision

1. **Keep the original uploaded files.** Each upload is stored in IndexedDB as an *import record*: original file name, size, raw text, upload time, plus summary metadata read from it (schemaVersion, addon version, exportedAt, characters, item counts). Raw text is kept so files can be re-downloaded exactly, and re-parsed with newer migrations after site updates.
2. **The working dataset is derived, never stored.** On load, all stored files are parsed → migrated → normalised, then **merged** into one `Dataset`:
   - Characters are keyed by `Name-Realm`. For each character, and for each location (bags, bank, mail, auctions) separately, the data with the newest `updatedAt` wins.
   - Item info: newest wins. Market data is kept **per realm (and faction, if the AH is per faction)**, with the newest scan winning.
   - Every merged piece of data records which import it came from (provenance), so the UI can show "bank data from file X, 3 days old".
3. **A "Local data" page** lists import records and lets the user see details, download the original file, export everything (all files + prefs as one JSON backup), import a backup, delete individual files, or clear everything.
4. **Prefs** (blacklist, strategy choice and params) are stored separately from imports, so clearing data doesn't wipe settings unless the user asks.

## Alternatives considered

- **Store only the merged, normalised dataset:** smaller, but can't re-download originals, and a model change would need a stored-data migration instead of just re-parsing.
- **Store only the latest file:** loses alts on other accounts, and loses a character's bank data when the latest file has none.

## Consequences

- Recommendations can use account-wide holdings (e.g. "you have 200 more Linen Cloth on your bank alt").
- Storage grows with uploads. Old files that are fully superseded can be flagged in the UI (and later auto-pruned) because provenance shows which files still contribute.
- The pipeline gains a **Merge** stage between Normalise and Filter.
- Market data must be scoped to realm/AH, because prices on different realms aren't comparable.
