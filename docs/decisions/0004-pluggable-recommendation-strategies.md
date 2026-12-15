# ADR-0004: Pluggable, user-selectable recommendation strategies

- **Status:** Accepted
- **Date:** 2026-12-15

## Context

There's no agreed strategy for recommending auctions yet, and the owner expects several approaches. Users may want to choose between them.

## Decision

Recommendation logic is implemented as **strategies** behind one interface (`RecommendationStrategy`, see `docs/recommendation-engine.md`), held in a registry. Each strategy declares its parameters declaratively, and the UI generates the settings form from them. The user picks the active strategy. Strategies are pure functions of (candidates, snapshot, params). Item exclusions such as the blacklist are applied by filters **before** strategies run.

## Alternatives considered

- **One built-in algorithm with config flags:** simpler at first, but every new idea complicates one function and the UI.

## Consequences

- Adding a strategy touches only its own folder plus one registry line.
- Compare mode and composition become possible later.
- The interface has to stay stable. Changes to it affect every strategy, so treat them like format changes: deliberate and documented.
