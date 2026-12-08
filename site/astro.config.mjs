// The Pastry website. Static output: .github/workflows/site.yml builds it, checks every link in dist/ and
// publishes dist/ to GitHub Pages. The domain lives in public/CNAME too; the workflow checks og:url, which Astro
// builds from `site`, against it.
import { defineConfig } from 'astro/config';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
  site: 'https://pastry.saltybytes.de',
  trailingSlash: 'always',
  build: { format: 'directory' },
  devToolbar: { enabled: false },
  // Compressed, a line break next to an inline element was dropped rather than kept as a space, gluing words to
  // links ("rewrite ofFlycut"). Three small pages do not need the bytes.
  compressHTML: false,
  vite: { plugins: [tailwindcss()] },
});
