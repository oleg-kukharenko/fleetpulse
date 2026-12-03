import adapter from '@sveltejs/adapter-static';
import { sveltekit } from '@sveltejs/kit/vite';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'vitest/config';

// Development: /api (REST and WebSocket) goes to the local stack.
// FLEETPULSE_API is set by tools/dashboard.sh from ci/ci.yaml.
const api = process.env.FLEETPULSE_API;

export default defineConfig({
  plugins: [
    tailwindcss(),
    // Single-page app: the API process serves the build (spec §8.1).
    sveltekit({ adapter: adapter({ fallback: 'index.html' }) }),
  ],
  server: api ? { host: true, proxy: { '/api': { target: api, ws: true } } } : {},
  test: { include: ['src/**/*.test.ts'] },
});
