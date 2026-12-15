# ADR-0005: Web stack: TypeScript, Vite, React

- **Status:** Proposed
- **Date:** 2026-12-15

## Context

We need a static-build toolchain suitable for GitHub Pages, a typed language for the domain model and strategy interfaces, and a UI library good at data-heavy tables and forms.

## Decision

TypeScript (strict) + Vite + React, tested with Vitest, linted with ESLint + Prettier. Core logic (`web/src/core`) stays framework-free. Only `web/src/ui` depends on React.

## Alternatives considered

- **Svelte / SvelteKit (static adapter):** less boilerplate, smaller bundles. A fine choice. Smaller ecosystem for data tables.
- **Preact:** React-compatible and smaller. Easy to switch to later.
- **No framework:** fine for a skeleton, but the UI (tables, filters, generated forms) will grow.

## Consequences

- Familiar tooling, lots of table/form libraries.
- Because core is framework-free, changing this decision only costs the UI layer.
