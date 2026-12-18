# Gauge website

The site at <https://kevalgangani.github.io/gauge/>, built with [Astro](https://astro.build), Tailwind CSS and React glass components.

- `src/pages/`: one file per page. Changelog, Download, Privacy, Security, Accessibility and Contributing read the repository docs at build time (`src/lib/docs.mjs`), so they never go stale. A renamed `##` section in README.md fails the build.
- `src/components/liquid-glass/`: glass buttons, cards, the accordion and the badge, copied unchanged from [liquid-glass](https://github.com/bilalgursen/liquid-glass) (MIT; see its `LICENSE` for the commit). They draw with WebGL2 and fall back to plain CSS without it.
- `src/components/glass/`: small wrappers the pages use: `GlassLink`, `GlassPanel`, `GlassFaq`, `GlassTag`. Glass needs colour behind it, so sections that use it sit on the `.wallpaper` backdrop in `src/styles/global.css`.
- `src/assets/`: screenshots, converted to WebP at build time. Retake them from `docs/images/` when the app's look changes.
- `public/`: files served as they are (icons, `robots.txt`, `llms.txt`, the social image).

```bash
pnpm install
pnpm dev          # http://localhost:4321/gauge/
pnpm build        # into dist/
pnpm test         # helpers, then the built pages: titles, descriptions, canonical links, broken links
```

Needs Node 22.23.4 or later. `.github/workflows/pages.yml` builds, tests and deploys it when `site/` or one of the docs changes on main.
