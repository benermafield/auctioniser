import { createTheme } from '@mantine/core';

/** Mantine theme (ADR-0008): dark, compact, gold accent. Keep it simple. */
export const theme = createTheme({
  primaryColor: 'yellow',
  primaryShade: { dark: 6 },
  defaultRadius: 'sm',
  fontFamily: 'system-ui, -apple-system, "Segoe UI", Roboto, sans-serif',
  headings: { fontWeight: '600' },
  components: {
    Table: { defaultProps: { striped: true, highlightOnHover: true, verticalSpacing: 6, fz: 'sm' } },
    Button: { defaultProps: { size: 'sm' } },
  },
});
