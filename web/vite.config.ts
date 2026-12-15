import { defineConfig } from 'vitest/config';
import react from '@vitejs/plugin-react';

// Served from https://<user>.github.io/auctioniser/ on GitHub Pages.
export default defineConfig({
  base: '/auctioniser/',
  plugins: [react()],
  server: {
    // allow importing ../fixtures (sample data) during dev
    fs: { allow: ['..'] },
  },
  test: {
    include: ['src/**/*.test.ts'],
    environment: 'node',
  },
});
