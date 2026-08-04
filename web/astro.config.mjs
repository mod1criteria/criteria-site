// @ts-check
import { defineConfig } from 'astro/config';

// `build.format: 'file'` emits releases.html rather than releases/index.html,
// which pairs with `cleanUrls` + `trailingSlash: false` in firebase.json.
export default defineConfig({
  site: 'https://criteria-site-prod.web.app',
  output: 'static',
  build: { format: 'file' },
});
