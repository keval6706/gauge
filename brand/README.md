# Gauge brand assets

Use the **SVG** files wherever possible: they stay sharp at every size. The PNG files are for places that don't accept SVG.

## Which file to use

| Where | File |
|---|---|
| The app's icon in Xcode | `macos/AppIcon.appiconset/` (drag it into `Assets.xcassets`, replacing `AppIcon`) |
| A ready-made `.icns` (DMG, scripts) | `macos/Gauge.icns` |
| macOS 26 Liquid Glass icon | `icon-composer-layers/1-track.svg`, `2-value-arc.svg`, `3-needle.svg`. Import them into Apple's **Icon Composer** as three layers on a graphite background (#3A3A40 → #121216) to make a layered `.icon` that gets the glass effect |
| Website, docs, slides (with the macOS shadow) | `svg/gauge-icon-macos.svg` · `png/gauge-icon-macos-*.png` |
| Avatars: GitHub org, Discord, social profiles | `svg/gauge-icon.svg` · `png/gauge-icon-1024.png` (fills the whole square, no shadow) |
| Header logo on a dark background | `svg/gauge-logo-horizontal-on-dark.svg` |
| Header logo on a light background | `svg/gauge-logo-horizontal-on-light.svg` |
| The mark alone, without the tile | `svg/gauge-glyph-on-dark.svg` · `svg/gauge-glyph-on-light.svg` |
| One colour only (print, engraving, menu bar template) | `svg/gauge-mono-black.svg` · `svg/gauge-mono-white.svg` |
| The name alone | `svg/gauge-wordmark-white.svg` · `svg/gauge-wordmark-black.svg` |
| Website favicon | `web/favicon.svg` (switches with the browser's light/dark mode) + `web/favicon.ico` + `web/apple-touch-icon.png` |
| GitHub → Settings → Social preview | `social/github-social-preview.png` (1280 × 640) |
| Top of README.md | `social/readme-banner-dark.png` / `social/readme-banner-light.png` (1600 × 400) |

To show the banner that matches the reader's GitHub theme in `README.md`:

```html
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/social/readme-banner-dark.png">
  <img alt="Gauge — Your Mac, at a glance." src="brand/social/readme-banner-light.png">
</picture>
```

For the website's `<head>`:

```html
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<link rel="icon" href="/favicon.ico" sizes="32x32">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
```

## Colours

| Name | Hex | Use |
|---|---|---|
| Graphite | `#3A3A40` → `#121216` | Icon tile, dark backgrounds |
| Signal Green | `#30D158` | Start of the arc, "healthy" |
| Signal Blue | `#0A84FF` | End of the arc, links, primary buttons |
| Needle White | `#F4F4F6` | Needle and text on dark |
| Alert Red | `#FF453A` | Warnings only. It never appears in the logo |

## The mark's geometry

These measurements use a 100 × 100 box:

- **Arc:** centre (50, 57), radius 32, sweeping 240° from 210° to −30°. The centre sits below the middle of the box because the arc opens downwards: this puts the mark's outline at y 20.5–77.5, optically centred on the tile.
- **Coloured part:** ends at 62% of the sweep, at the 61.2° point.
- **Needle:** runs from the hub towards that end point and is 22 units long.
- **Stroke widths:** 9 for the arc and 4.2 for the needle.
- **Hub:** radius 5.5.
- **Single-colour version:** thicker strokes, so it still reads at 16 px.
- **macOS tile:** 824 × 824 on a 1024 × 1024 canvas, 100 px from every edge (Apple's icon grid); the drop shadow falls below it.

Every file is generated from these same measurements, so they all match. To change the mark, change the numbers in `scripts/brand/generate.py` and regenerate everything.

## Regenerating the assets

```sh
python3 scripts/brand/generate.py
```

This rewrites every file in `brand/` and the app's icons (`App/Gauge/AppIcon.icon/Assets/` and `App/Gauge/Assets.xcassets/AppIcon.appiconset/`). It needs only what comes with macOS and Xcode: Python 3 with Pillow, `swiftc` (the script compiles a small WebKit renderer, so the PNGs look exactly as Safari draws the SVGs) and `iconutil`. The wordmarks use the system font, so render them on a Mac. After regenerating, check the `.icon` in Icon Composer and review the PNG diffs before committing.

## Don't

Don't recolour the arc, rotate or stretch the mark, add glows, or use the coloured mark in the macOS menu bar. Use the single-colour version there.

## Fonts: please read

The wordmark uses **SF Pro Display Semibold**, Apple's system font.

- **Inside the app:** SF is fine to use.
- **Wordmark SVGs:** they contain live text, so they look right only on Apple devices or wherever SF is installed. Use the PNG versions elsewhere.
- **Licence:** Apple only licenses SF for designing user interfaces for Apple platforms. Before you use the wordmark in public marketing (website logo, merch, print), consider redrawing it in an open font such as **Inter** (SIL Open Font License), which looks very close.
