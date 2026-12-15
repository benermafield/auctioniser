# Auctioniser docs

Start with [`../CLAUDE.md`](../CLAUDE.md) for the overview and working agreements.

| Doc | What it covers |
|---|---|
| [vision.md](vision.md) | Problem, goals, non-goals, user flow |
| [architecture.md](architecture.md) | System overview, repo layout, layers, pipeline, extension points |
| [export-format.md](export-format.md) | The addon → site file contract (versioned) |
| [addon.md](addon.md) | In-game addon design |
| [web-app.md](web-app.md) | Website design: pages, state, blacklist, build and deploy |
| [recommendation-engine.md](recommendation-engine.md) | Pluggable strategy system |
| [roadmap.md](roadmap.md) | Phases and backlog |
| [open-questions.md](open-questions.md) | Undecided things, and resolved ones |
| [glossary.md](glossary.md) | Terms |
| [decisions/](decisions/) | Architecture Decision Records |

## Doc conventions

- Each doc starts with a **Status** line (`planning`, `draft`, `stable`) when it describes something not yet built.
- Mark undecided choices as *proposed* and link to the matching open question or ADR.
- Update docs in the same change as the code they describe.
