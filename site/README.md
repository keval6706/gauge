# Gauge website

The site at <https://kevalgangani.github.io/gauge/>, built with [Astro](https://astro.build), Tailwind CSS and one Preact component.

- `src/pages/`: one file per page. Changelog, Download, Privacy, Security, Accessibility and Contributing read the repository docs at build time (`src/lib/docs.mjs`), so they never go stale. A renamed `##` section in README.md fails the build.
- `src/components/LiveDemo.jsx`: the "Try Gauge live" desktop on the home page. Its readings are made up; its layout follows the app's dropdowns and Settings.
- `src/assets/`: screenshots, converted to WebP at build time. Retake them from `docs/images/` when the app's look changes.
- `public/`: files served as they are (icons, `robots.txt`, `llms.txt`, the social image).

```bash
npm ci
npm run dev       # http://localhost:4321/gauge/
npm run build     # into dist/
npm test          # helpers, then the built pages: titles, descriptions, canonical links, broken links
```

Needs Node 22.23.4 or later. `.github/workflows/pages.yml` builds, tests and deploys it when `site/` or one of the docs changes on main.
