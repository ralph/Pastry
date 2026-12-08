// The Pastry website. Static output: .github/workflows/site.yml builds it, checks every link in dist/ and
// publishes dist/ to GitHub Pages. The domain lives in public/CNAME too; the workflow checks the two agree.
import { defineConfig } from 'astro/config';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
  site: 'https://pastry.saltybytes.de',
  trailingSlash: 'always',
  build: { format: 'directory' },
  devToolbar: { enabled: false },
  vite: { plugins: [tailwindcss()] },
});
