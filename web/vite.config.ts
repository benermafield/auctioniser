import { defineConfig } from 'vitest/config';
import react from '@vitejs/plugin-react';

// Served from https://<user>.github.io/auctioniser/ on GitHub Pages.
export default defineConfig({
  base: '/auctioniser/',
  plugins: [react()],
  // Mantine makes one ~550 kB bundle (~170 kB gzipped): fine for this app (ADR-0008).
  build: { chunkSizeWarningLimit: 800 },
  server: {
    // allow importing ../fixtures (sample data) during dev
    fs: { allow: ['..'] },
  },
  test: {
    include: ['src/**/*.test.ts'],
    environment: 'node',
  },
});
