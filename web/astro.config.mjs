// @ts-check
import { defineConfig } from 'astro/config';

// `build.format: 'file'` emits releases.html rather than releases/index.html,
// which pairs with `cleanUrls` + `trailingSlash: false` in firebase.json.
export default defineConfig({
  site: 'https://criteria-site-prod.web.app',
  output: 'static',
  build: { format: 'file' },
  i18n: {
    defaultLocale: 'ko',
    locales: ['ko', 'en', 'ja', 'zh'],
    // Korean serves from `/`; the other locales are prefixed (`/en`, `/ja`, `/zh`).
    routing: { prefixDefaultLocale: false },
  },
});
