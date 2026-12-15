# ADR-0008: Mantine as the UI component library

- **Status:** Accepted
- **Date:** 2026-12-15
- **Supersedes:** the "plain CSS, no component library" part of [ADR-0005](0005-web-stack.md)

## Context

ADR-0005 chose plain CSS and native HTML elements. The owner then asked for the site to "look a bit nicer" using a UI library and basic styling choices. It should still be function over form, not overboard, and be whatever is easiest to work with.

## Decision

Use **Mantine** (`@mantine/core`, `@mantine/hooks`), plus:
- `@mantine/dropzone` for file upload,
- `@mantine/modals` for confirm dialogs,
- `@tabler/icons-react` for icons (Mantine's usual icon set).

How it's used:
- Dark colour scheme, gold (`yellow`) primary colour, compact defaults, in `web/src/ui/theme.ts`.
- Style with **component props** (`c="dimmed"`, `gap="md"`, `variant="light"`, …) and Mantine layout components (`Stack`, `Group`, `AppShell`). Don't write custom CSS for things Mantine covers.
- `web/src/ui/styles.css` keeps only what Mantine doesn't do: WoW item-quality colours, g/s/c money colours, numeric table cells.
- Core logic stays framework-free. Only `web/src/ui` uses Mantine.

## Alternatives considered

- **shadcn/ui + Tailwind:** popular and AI-friendly, but needs Tailwind setup and component source files copied into the repo. More to maintain for a "bit nicer" goal.
- **MUI:** heavier and more opinionated (Material look).
- **Classless CSS (Pico, Water.css):** prettier native elements, but no tables with sticky headers, drop zone, modals, badges or tooltips.

## Consequences

- Consistent, decent-looking UI with little code, plus a dark theme out of the box.
- Larger bundle (~170 kB JS and ~40 kB CSS gzipped). Fine for a desktop tool. The Vite chunk warning limit is raised to match.
- Mantine is a dependency to keep updated (major versions occasionally rename props).
