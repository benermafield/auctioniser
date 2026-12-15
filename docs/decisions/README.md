# Architecture Decision Records

Short records of significant decisions: what was decided, why, and what follows from it.

- Copy [0000-template.md](0000-template.md) to `NNNN-short-title.md` using the next number.
- **Status** is one of: `Proposed` (not yet confirmed by the owner), `Accepted`, `Superseded by ADR-NNNN`, `Rejected`.
- Never rewrite the decision in an Accepted ADR. Write a new ADR that supersedes it, and update the old one's status.

| ADR | Title | Status |
|---|---|---|
| [0001](0001-client-side-static-site.md) | Client-side static site on GitHub Pages | Accepted |
| [0002](0002-monorepo-addon-and-site.md) | Addon and site in one repository | Accepted |
| [0003](0003-export-via-savedvariables.md) | Export via SavedVariables, as native Lua tables | Proposed |
| [0004](0004-pluggable-recommendation-strategies.md) | Pluggable, user-selectable recommendation strategies | Accepted |
| [0005](0005-web-stack.md) | Web stack: TypeScript, Vite, React, plain CSS | Accepted (styling superseded by 0008) |
| [0006](0006-local-data-library.md) | Local data library of uploaded files, merged across characters | Accepted |
| [0007](0007-auctionator-price-source.md) | Auctionator is the price source (replacing Auctioneer) | Accepted |
| [0008](0008-mantine-ui-library.md) | Mantine as the UI component library | Accepted |
| [0009](0009-auctionator-scan-and-history.md) | Read Auctionator's Full Scan and price history (beyond API v1) | Accepted |
| [0010](0010-in-game-recommendations.md) | In-game recommendations alongside the site | Accepted |
