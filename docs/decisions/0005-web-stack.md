# ADR-0005: Web stack: TypeScript, Vite, React, plain CSS

- **Status:** Accepted. The styling part (plain CSS, no component library) is superseded by [ADR-0008](0008-mantine-ui-library.md)
- **Date:** 2026-12-15

## Context

We need a static-build toolchain suitable for GitHub Pages, a typed language for the domain model and strategy interfaces, and a UI library good at data-heavy tables and forms. The owner asked for whatever stack works best **for developing with AI (Claude)**, and a **plain, functional UI: function over form, nothing elaborate**. Desktop only. Mobile isn't a target.

## Decision

- **TypeScript (strict)**: types act as guardrails for AI-written code and document the domain model.
- **Vite**: simple static build, `base` path for Pages, fast dev server.
- **React** (function components + hooks): the most widely used UI library, so it's the one AI assistants know best and produce the most reliable code for.
- **Vitest**: same config as Vite. Core logic is tested in Node against fixtures.
- **Plain CSS** (one small stylesheet, native HTML elements, no component library or CSS framework) to start. Add a library only when a real need appears (e.g. a table library if sorting and filtering outgrow a simple component).
- **Minimal dependencies** in general. Every dependency is something to keep updated and something the AI has to understand.

Core logic (`web/src/core`) stays framework-free. Only `web/src/ui` depends on React.

## Alternatives considered

- **Svelte / SvelteKit (static adapter):** less boilerplate, but less training data, and its syntax changed between versions (Svelte 5 runes), which makes AI output less reliable.
- **Preact:** React-compatible and smaller. Size doesn't matter much here, so not worth deviating.
- **Component/CSS libraries (MUI, Tailwind, shadcn…):** more polish than wanted, more dependencies and conventions.
- **No framework:** fine for a skeleton, but the UI (tables, filters, generated forms, several pages) will grow.

## Consequences

- Familiar, well-documented tooling. AI-written code is consistent and easy to review.
- Because core is framework-free, changing this decision later only costs the UI layer.
- The UI will look plain by design. Styling can be improved later without changing the structure.
