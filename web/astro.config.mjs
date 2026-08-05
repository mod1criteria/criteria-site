// @ts-check
import { fileURLToPath } from 'node:url';
import { defineConfig } from 'astro/config';

const repoRoot = fileURLToPath(new URL('..', import.meta.url));

// `build.format: 'file'` emits releases.html rather than releases/index.html,
// which pairs with `cleanUrls` + `trailingSlash: false` in firebase.json.
export default defineConfig({
  site: 'https://criteria-site-prod.web.app',
  output: 'static',
  build: { format: 'file' },
  vite: {
    server: {
      // `src/config.ts` imports `products.json` from the repository root, one
      // level above this Astro project. `astro build` bundles it either way,
      // but `astro dev` refuses to serve files outside the project without
      // this — the symptom is a 403 on the config module, not a build error.
      fs: { allow: [repoRoot] },
    },
  },
  i18n: {
    defaultLocale: 'ko',
    locales: ['ko', 'en', 'ja', 'zh'],
    // Korean serves from `/`; the other locales are prefixed (`/en`, `/ja`, `/zh`).
    routing: { prefixDefaultLocale: false },
  },
});
