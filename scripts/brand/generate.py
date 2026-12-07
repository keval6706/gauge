#!/usr/bin/env python3
"""Regenerate every Gauge brand asset from one set of measurements.

Writes brand/ (SVG, PNG, macOS, web, social, Icon Composer layers) and the app's
icons (App/Gauge/AppIcon.icon layers and Assets.xcassets/AppIcon.appiconset).

Needs only what ships with macOS + Xcode: python3 with Pillow, swiftc (WebKit
renders the SVG and HTML), iconutil. See brand/README.md for usage.
"""

from __future__ import annotations

import argparse
import math
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[2]

# ---------------------------------------------------------------- geometry


@dataclass(frozen=True)
class Mark:
    """The gauge mark in a 100 x 100 box."""

    cx: float = 50.0
    cy: float = 57.0
    radius: float = 32.0
    start_deg: float = 210.0
    sweep_deg: float = 240.0
    value: float = 0.62
    needle_length: float = 22.0


@dataclass(frozen=True)
class Strokes:
    arc: float
    needle: float
    hub: float


COLOUR_STROKES = Strokes(arc=9, needle=4.2, hub=5.5)
MONO_STROKES = Strokes(arc=10, needle=6, hub=7)
FAVICON_STROKES = Strokes(arc=11, needle=6.5, hub=7.5)

GREEN, BLUE = "#30D158", "#0A84FF"
GRAPHITE_TOP, GRAPHITE_BOTTOM = "#3A3A40", "#121216"
NEEDLE_WHITE = "#F4F4F6"
FONT_STACK = "'SF Pro Display', -apple-system, BlinkMacSystemFont, 'Helvetica Neue', sans-serif"

# macOS icon grid: an 824 px tile on a 1024 px canvas, 100 px margin on every side.
MACOS_CANVAS, MACOS_TILE, MACOS_MARGIN = 1024, 824, 100


def f2(v: float) -> str:
    return f"{v:.2f}"


def num(v: float) -> str:
    return str(int(v)) if float(v).is_integer() else f"{v:g}"


def polar(m: Mark, deg: float, length: float) -> tuple[float, float]:
    a = math.radians(deg)
    return m.cx + length * math.cos(a), m.cy - length * math.sin(a)


def mark_points(m: Mark) -> dict[str, tuple[float, float]]:
    value_deg = m.start_deg - m.sweep_deg * m.value
    return {
        "start": polar(m, m.start_deg, m.radius),
        "end": polar(m, m.start_deg - m.sweep_deg, m.radius),
        "value": polar(m, value_deg, m.radius),
        "needle": polar(m, value_deg, m.needle_length),
    }


def arc_gradient(m: Mark, gid: str = "arc") -> str:
    p = mark_points(m)
    (sx, sy), (vx, vy) = p["start"], p["value"]
    return (
        f'<linearGradient id="{gid}" gradientUnits="userSpaceOnUse" x1="{f2(sx)}" y1="{f2(sy - m.radius / 4)}" '
        f'x2="{f2(vx)}" y2="{f2(vy)}"><stop offset="0" stop-color="{GREEN}"/>'
        f'<stop offset="1" stop-color="{BLUE}"/></linearGradient>'
    )


def _el(tag: str, pre: str, geometry: str, post: str) -> str:
    """One SVG element; `pre` attributes come before the geometry, `post` after it."""
    parts = [p for p in (pre, geometry, post) if p]
    return f"<{tag} {' '.join(parts)}/>"


def _arc_d(m: Mark, to: tuple[float, float], sweep: float) -> str:
    (sx, sy), r = mark_points(m)["start"], num(m.radius)
    large = 1 if sweep > 180 else 0
    return f'd="M{f2(sx)} {f2(sy)} A{r} {r} 0 {large} 1 {f2(to[0])} {f2(to[1])}"'


def track_path(m: Mark, post: str, pre: str = "") -> str:
    return _el("path", pre, _arc_d(m, mark_points(m)["end"], m.sweep_deg), post)


def value_path(m: Mark, post: str, pre: str = "") -> str:
    return _el("path", pre, _arc_d(m, mark_points(m)["value"], m.sweep_deg * m.value), post)


def needle_line(m: Mark, post: str, pre: str = "") -> str:
    nx, ny = mark_points(m)["needle"]
    return _el("line", pre, f'x1="{num(m.cx)}" y1="{num(m.cy)}" x2="{f2(nx)}" y2="{f2(ny)}"', post)


def hub_circle(m: Mark, r: float, post: str, pre: str = "") -> str:
    return _el("circle", pre, f'cx="{num(m.cx)}" cy="{num(m.cy)}" r="{num(r)}"', post)


def colour_mark(m: Mark, track: str, ink: str, s: Strokes = COLOUR_STROKES) -> str:
    """Track + gradient arc + needle + hub, as used on tiles and glyphs."""
    w = f'stroke-width="{num(s.arc)}" stroke-linecap="round"'
    return (
        track_path(m, f'fill="none" stroke="{track}" {w}')
        + value_path(m, f'fill="none" stroke="url(#arc)" {w}')
        + needle_line(m, f'stroke="{ink}" stroke-width="{num(s.needle)}" stroke-linecap="round"')
        + hub_circle(m, s.hub, f'fill="{ink}"')
    )


def svg_doc(w: int, h: int, defs: str, body: str) -> str:
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}"><defs>{defs}</defs>{body}</svg>'


# ---------------------------------------------------------------- tile


def squircle(cx: float, cy: float, half: float, exponent: float = 5.0, steps: int = 720) -> str:
    """Superellipse |x|^n + |y|^n = 1 as a closed polyline (0.5 degree steps)."""
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        c, s = math.cos(t), math.sin(t)
        x = cx + half * math.copysign(abs(c) ** (2 / exponent), c)
        y = cy + half * math.copysign(abs(s) ** (2 / exponent), s)
        pts.append(f"{x:.2f} {y:.2f}")
    return "M" + " L".join(pts) + " Z"


TILE_DEFS = (
    f'<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{GRAPHITE_TOP}"/>'
    f'<stop offset="1" stop-color="{GRAPHITE_BOTTOM}"/></linearGradient>'
    '<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.30"/>'
    '<stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0.04"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0.10"/>'
    '</linearGradient><filter id="shadow" x="-20%" y="-20%" width="140%" height="150%">'
    '<feDropShadow dx="0" dy="10" stdDeviation="14" flood-color="#000" flood-opacity="0.35"/></filter>'
)


def tile(m: Mark, x: float, y: float, size: float, shadow: bool, filter_id: str = "shadow") -> str:
    """Graphite squircle tile with rim light and the colour mark, at (x, y)."""
    path = squircle(x + size / 2, y + size / 2, size / 2)
    group = f'<g filter="url(#{filter_id})">' if shadow else "<g>"
    return (
        f'{group}<path d="{path}" fill="url(#bg)"/></g>'
        f'<path d="{path}" fill="none" stroke="url(#rim)" stroke-width="{f2(size * 0.005)}"/>'
        f'<g transform="translate({f2(x)} {f2(y)}) scale({size / 100:.4f})">'
        + colour_mark(m, "rgba(255,255,255,0.16)", "#FFFFFF")
        + "</g>"
    )


def tile_defs(m: Mark) -> str:
    return arc_gradient(m) + TILE_DEFS


# ---------------------------------------------------------------- SVG files


def wordmark(x: float, y: float, size: float, fill: str) -> str:
    return (
        f'<text x="{num(x)}" y="{num(y)}" font-size="{num(size)}" font-family="{FONT_STACK}" '
        f'font-weight="600" letter-spacing="-0.035em" fill="{fill}">Gauge</text>'
    )


def mono(m: Mark, colour: str) -> str:
    s = MONO_STROKES
    w = f'stroke-width="{num(s.arc)}" stroke-linecap="round"'
    body = (
        track_path(m, f'fill="none" stroke="{colour}" stroke-opacity="0.35" {w}')
        + value_path(m, f'fill="none" stroke="{colour}" {w}')
        + needle_line(m, f'stroke="{colour}" stroke-width="{num(s.needle)}" stroke-linecap="round"')
        + hub_circle(m, s.hub, f'fill="{colour}"')
    )
    return svg_doc(100, 100, "", body)


def favicon(m: Mark) -> str:
    s = FAVICON_STROKES
    style = (
        "<style>.n{fill:#121216;stroke:#121216}.t{stroke:rgba(0,0,0,.12)}@media (prefers-color-scheme: dark)"
        "{.n{fill:#fff;stroke:#fff}.t{stroke:rgba(255,255,255,.2)}}</style>"
    )
    w = f'stroke-width="{num(s.arc)}" stroke-linecap="round"'
    body = (
        track_path(m, f'fill="none" {w}', pre='class="t"')
        + value_path(m, f'fill="none" stroke="url(#arc)" {w}')
        + needle_line(m, f'stroke-width="{num(s.needle)}" stroke-linecap="round"', pre='class="n"')
        + hub_circle(m, s.hub, "", pre='class="n"')
    )
    return svg_doc(100, 100, style + arc_gradient(m), body)


def icon_composer_layers(m: Mark) -> dict[str, str]:
    s = COLOUR_STROKES
    w = f'stroke-width="{num(s.arc)}" stroke-linecap="round"'

    def layer(defs: str, body: str) -> str:
        return svg_doc(1024, 1024, defs, f'<g transform="scale(10.24)">{body}</g>')

    return {
        "1-track.svg": layer("", track_path(m, f'fill="none" stroke="#FFFFFF" stroke-opacity="0.18" {w}')),
        "2-value-arc.svg": layer(arc_gradient(m), value_path(m, f'fill="none" stroke="url(#arc)" {w}')),
        "3-needle.svg": layer(
            "",
            needle_line(m, f'stroke="#FFFFFF" stroke-width="{num(s.needle)}" stroke-linecap="round"')
            + hub_circle(m, s.hub, 'fill="#FFFFFF"'),
        ),
    }


def horizontal_logo(m: Mark, fill: str) -> str:
    return svg_doc(420, 120, tile_defs(m), tile(m, 0, 0, 120, shadow=False) + wordmark(146, 88, 84, fill))


def brand_svgs(m: Mark) -> dict[str, str]:
    return {
        "svg/gauge-icon.svg": svg_doc(1024, 1024, tile_defs(m), tile(m, 0, 0, 1024, shadow=False)),
        "svg/gauge-icon-macos.svg": svg_doc(
            1024, 1024, tile_defs(m), tile(m, MACOS_MARGIN, MACOS_MARGIN, MACOS_TILE, shadow=True)
        ),
        "svg/gauge-glyph-on-dark.svg": svg_doc(100, 100, arc_gradient(m), colour_mark(m, "rgba(255,255,255,0.16)", "#FFFFFF")),
        "svg/gauge-glyph-on-light.svg": svg_doc(100, 100, arc_gradient(m), colour_mark(m, "rgba(0,0,0,0.10)", GRAPHITE_BOTTOM)),
        "svg/gauge-mono-black.svg": mono(m, "#000000"),
        "svg/gauge-mono-white.svg": mono(m, "#FFFFFF"),
        "svg/gauge-logo-horizontal-on-dark.svg": horizontal_logo(m, NEEDLE_WHITE),
        "svg/gauge-logo-horizontal-on-light.svg": horizontal_logo(m, GRAPHITE_BOTTOM),
        "svg/gauge-wordmark-white.svg": svg_doc(300, 100, "", wordmark(0, 76, 96, NEEDLE_WHITE)),
        "svg/gauge-wordmark-black.svg": svg_doc(300, 100, "", wordmark(0, 76, 96, GRAPHITE_BOTTOM)),
        "web/favicon.svg": favicon(m),
    }


# ---------------------------------------------------------------- social images


def watermark(m: Mark, x: float, y: float, scale: float, track: str, ink: str, arc_alpha: float, ink_alpha: float) -> str:
    """Large, faint glyph that bleeds off the right edge of a banner."""
    s = COLOUR_STROKES
    w = f'stroke-width="{num(s.arc)}" stroke-linecap="round"'
    return (
        f'<g transform="translate({num(x)} {num(y)}) scale({num(scale)})">'
        f'<g opacity="{arc_alpha}">'
        + track_path(m, f'fill="none" stroke="{track}" {w}')
        + value_path(m, f'fill="none" stroke="url(#arc)" {w}')
        + f'</g><g opacity="{ink_alpha}">'
        + needle_line(m, f'stroke="{ink}" stroke-width="{num(s.needle)}" stroke-linecap="round"')
        + hub_circle(m, s.hub, f'fill="{ink}"')
        + "</g></g>"
    )


@dataclass(frozen=True)
class Theme:
    bg_from: str
    bg_to: str
    title: str
    tagline: str
    track: str
    ink: str
    arc_alpha: float
    ink_alpha: float
    shadow_opacity: float


DARK = Theme("#29292F", "#0E0E11", NEEDLE_WHITE, "#A9A9AC", "rgba(255,255,255,0.16)", "#FFFFFF", 0.15, 0.15, 0.5)
LIGHT = Theme("#FEFEFE", "#ECEEF3", GRAPHITE_BOTTOM, "#6D6D70", "rgba(0,0,0,0.10)", GRAPHITE_BOTTOM, 0.16, 0.13, 0.3)


def social_defs(m: Mark, t: Theme, w: int, h: int, shadow_blur: float, shadow_dy: float) -> str:
    # A CSS-style 160deg gradient: its 0% and 100% fall exactly on the top-left and bottom-right corners.
    a = math.radians(160)
    dx, dy = math.sin(a), -math.cos(a)
    half = (abs(w * math.sin(a)) + abs(h * math.cos(a))) / 2
    x1, y1 = w / 2 - dx * half, h / 2 - dy * half
    x2, y2 = w / 2 + dx * half, h / 2 + dy * half
    return (
        tile_defs(m)
        + f'<linearGradient id="page" gradientUnits="userSpaceOnUse" x1="{f2(x1)}" y1="{f2(y1)}" x2="{f2(x2)}" y2="{f2(y2)}">'
        f'<stop offset="0" stop-color="{t.bg_from}"/><stop offset="1" stop-color="{t.bg_to}"/></linearGradient>'
        '<radialGradient id="glow" cx="0.76" cy="0.38" r="0.6"><stop offset="0" stop-color="#0A84FF" stop-opacity="0.2"/>'
        '<stop offset="1" stop-color="#0A84FF" stop-opacity="0"/></radialGradient>'
        f'<filter id="lift" x="-50%" y="-50%" width="200%" height="200%"><feDropShadow dx="0" dy="{num(shadow_dy)}" '
        f'stdDeviation="{num(shadow_blur)}" flood-color="#000" flood-opacity="{t.shadow_opacity}"/></filter>'
    )


def app_tile(m: Mark, x: float, y: float, size: float) -> str:
    return tile(m, x, y, size, shadow=True, filter_id="lift")


def text(x: float, y: float, size: float, weight: int, fill: str, body: str, spacing: str = "-0.035em") -> str:
    return (
        f'<text x="{num(x)}" y="{num(y)}" font-size="{num(size)}" font-family="{FONT_STACK}" font-weight="{weight}" '
        f'letter-spacing="{spacing}" fill="{fill}">{body}</text>'
    )


def tagline(x: float, y: float, size: float, t: Theme, accent: tuple[float, float]) -> str:
    """'Your Mac, at a glance.' with the last words in the arc's green-to-blue (accent = their x range)."""
    grad = (
        f'<defs><linearGradient id="tag" gradientUnits="userSpaceOnUse" x1="{num(accent[0])}" y1="0" x2="{num(accent[1])}" y2="0">'
        f'<stop offset="0" stop-color="{GREEN}"/><stop offset="1" stop-color="{BLUE}"/></linearGradient></defs>'
    )
    return grad + text(x, y, size, 400, t.tagline, 'Your Mac, <tspan fill="url(#tag)">at a glance.</tspan>', "-0.01em")


def readme_banner(m: Mark, t: Theme) -> str:
    w, h = 1600, 400
    body = (
        f'<rect width="{w}" height="{h}" fill="url(#page)"/>'
        + watermark(m, 1150, -34, 5, t.track, t.ink, t.arc_alpha, t.ink_alpha)
        + app_tile(m, 110, 116, 168)
        + text(318, 214, 103, 600, t.title, "Gauge")
        + tagline(318, 270.5, 33, t, (464, 620))
    )
    return svg_doc(w, h, social_defs(m, t, w, h, 16, 14), body)


PILLS = (("Open source", 96, 142), ("Native macOS", 248, 154), ("No telemetry", 412, 144))


def pill(label: str, x: float, width: float) -> str:
    return (
        f'<rect x="{num(x + 0.5)}" y="504.5" width="{num(width - 1)}" height="37" rx="18.5" fill="#FFFFFF" fill-opacity="0.06" '
        'stroke="#FFFFFF" stroke-opacity="0.14"/>'
        + f'<text x="{num(x + width / 2)}" y="531" text-anchor="middle" font-size="19" font-family="{FONT_STACK}" '
        f'font-weight="400" fill="{NEEDLE_WHITE}">{label}</text>'
    )


def social_preview(m: Mark) -> str:
    w, h, t = 1280, 640, DARK
    body = (
        f'<rect width="{w}" height="{h}" fill="url(#page)"/><rect width="{w}" height="{h}" fill="url(#glow)"/>'
        + watermark(m, 709.5, 44.5, 7, t.track, t.ink, 0.22, 0.21)
        + app_tile(m, 96, 149, 140)
        + text(96, 406, 112, 600, t.title, "Gauge")
        + tagline(96, 468, 34, t, (246, 406))
        + "".join(pill(*p) for p in PILLS)
    )
    return svg_doc(w, h, social_defs(m, t, w, h, 16, 14), body)


# ---------------------------------------------------------------- rendering

# WebKit renders the SVG/HTML exactly as Safari would (fonts, filters, gradients).
RENDER_SWIFT = r"""
import AppKit
import WebKit

final class Renderer: NSObject, WKNavigationDelegate {
    let web: WKWebView
    let out: URL
    let w: Int
    let h: Int
    init(svg: URL, out: URL, w: Int, h: Int) {
        self.out = out; self.w = w; self.h = h
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        super.init()
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
        guard let data = try? Data(contentsOf: svg) else { fail("cannot read \(svg.path)") }
        let html = "<!doctype html><html><head><style>html,body{margin:0;padding:0;background:transparent;overflow:hidden}"
            + "img{display:block;width:\(w)px;height:\(h)px}</style></head><body>"
            + "<img src=\"data:image/svg+xml;base64,\(data.base64EncodedString())\"></body></html>"
        web.loadHTMLString(html, baseURL: nil)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.snap() }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail("\(error)") }
    func fail(_ message: String) -> Never {
        FileHandle.standardError.write("render failed: \(message)\n".data(using: .utf8)!)
        exit(1)
    }
    func snap() {
        let cfg = WKSnapshotConfiguration()
        cfg.rect = CGRect(x: 0, y: 0, width: w, height: h)
        cfg.snapshotWidth = NSNumber(value: w)
        web.takeSnapshot(with: cfg) { img, err in
            guard let img = img, let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                self.fail("\(String(describing: err))")
            }
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: self.w, pixelsHigh: self.h, bitsPerSample: 8,
                                       samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                       bytesPerRow: 0, bitsPerPixel: 0)!
            let ctx = NSGraphicsContext(bitmapImageRep: rep)!
            ctx.imageInterpolation = .high
            ctx.cgContext.clear(CGRect(x: 0, y: 0, width: self.w, height: self.h))
            ctx.cgContext.draw(cg, in: CGRect(x: 0, y: 0, width: self.w, height: self.h))
            ctx.flushGraphics()
            do { try rep.representation(using: .png, properties: [:])!.write(to: self.out) } catch { self.fail("\(error)") }
            exit(0)
        }
    }
}

let args = CommandLine.arguments
guard args.count == 5, let w = Int(args[3]), let h = Int(args[4]) else {
    FileHandle.standardError.write("usage: render <in.svg> <out.png> <width> <height>\n".data(using: .utf8)!)
    exit(2)
}
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let renderer = Renderer(svg: URL(fileURLWithPath: args[1]), out: URL(fileURLWithPath: args[2]), w: w, h: h)
DispatchQueue.main.asyncAfter(deadline: .now() + 30) { renderer.fail("timeout") }
app.run()
"""


class Rasterizer:
    """Compiles the WebKit renderer once, then turns SVG strings into PNG files."""

    def __init__(self, work: Path) -> None:
        self.work = work
        src = work / "render.swift"
        src.write_text(RENDER_SWIFT)
        self.binary = work / "render"
        subprocess.run(["swiftc", "-O", str(src), "-o", str(self.binary)], check=True, capture_output=True, text=True)
        self.count = 0

    def png(self, svg: str, out: Path, w: int, h: int | None = None) -> Path:
        self.count += 1
        src = self.work / f"in-{self.count}.svg"
        src.write_text(svg)
        out.parent.mkdir(parents=True, exist_ok=True)
        result = subprocess.run(
            [str(self.binary), str(src), str(out), str(w), str(h or w)], capture_output=True, text=True, timeout=60
        )
        if result.returncode != 0:
            raise RuntimeError(f"rendering {out} failed: {result.stderr.strip()}")
        return out


# ---------------------------------------------------------------- outputs

APPICONSET = {
    "icon_16x16.png": 16,
    "icon_16x16@2x.png": 32,
    "icon_32x32.png": 32,
    "icon_32x32@2x.png": 64,
    "icon_128x128.png": 128,
    "icon_128x128@2x.png": 256,
    "icon_256x256.png": 256,
    "icon_256x256@2x.png": 512,
    "icon_512x512.png": 512,
    "icon_512x512@2x.png": 1024,
}


def write(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content + "\n")


def build_svgs(m: Mark, brand: Path, app: Path) -> dict[str, str]:
    svgs = brand_svgs(m)
    for rel, content in svgs.items():
        write(brand / rel, content)
    for name, content in icon_composer_layers(m).items():
        write(brand / "icon-composer-layers" / name, content)
        write(app / "AppIcon.icon" / "Assets" / name, content)
    return svgs


# WebKit computes the tile's drop shadow too coarsely below this size, so smaller
# macOS icons are box-filtered down from the 1024 px render instead.
DIRECT_RENDER_MIN = 128


def macos_icon(svgs: dict[str, str], r: Rasterizer, out: Path, size: int, master: Path) -> None:
    if size >= DIRECT_RENDER_MIN:
        r.png(svgs["svg/gauge-icon-macos.svg"], out, size)
        return
    with Image.open(master) as im:
        im.convert("RGBa").resize((size, size), Image.BOX).convert("RGBA").save(out)


def build_pngs(svgs: dict[str, str], r: Rasterizer, brand: Path) -> Path:
    """Writes brand/png and returns the 1024 px macOS icon render."""
    png = brand / "png"
    for size in (256, 512, 1024):
        r.png(svgs["svg/gauge-icon.svg"], png / f"gauge-icon-{size}.png", size)
    master = r.png(svgs["svg/gauge-icon-macos.svg"], png / "gauge-icon-macos-1024.png", 1024)
    for size in (16, 32, 64, 128, 256, 512):
        macos_icon(svgs, r, png / f"gauge-icon-macos-{size}.png", size, master)
    for tone in ("dark", "light"):
        r.png(svgs[f"svg/gauge-glyph-on-{tone}.svg"], png / f"gauge-glyph-on-{tone}-512.png", 512)
        r.png(svgs[f"svg/gauge-logo-horizontal-on-{tone}.svg"], png / f"gauge-logo-horizontal-on-{tone}.png", 840, 240)
    for tone in ("black", "white"):
        r.png(svgs[f"svg/gauge-mono-{tone}.svg"], png / f"gauge-mono-{tone}-512.png", 512)
        r.png(svgs[f"svg/gauge-wordmark-{tone}.svg"], png / f"gauge-wordmark-{tone}.png", 600, 200)
    return master


def build_macos(svgs: dict[str, str], r: Rasterizer, brand: Path, app: Path, work: Path, master: Path) -> None:
    iconset = work / "Gauge.iconset"
    iconset.mkdir(exist_ok=True)
    for name, size in APPICONSET.items():
        macos_icon(svgs, r, iconset / name, size, master)
    for dest in (brand / "macos" / "AppIcon.appiconset", app / "Assets.xcassets" / "AppIcon.appiconset"):
        dest.mkdir(parents=True, exist_ok=True)
        for name in APPICONSET:
            shutil.copyfile(iconset / name, dest / name)
    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(brand / "macos" / "Gauge.icns")], check=True)


def build_web(svgs: dict[str, str], r: Rasterizer, brand: Path, work: Path) -> None:
    web = brand / "web"
    icon = svgs["svg/gauge-icon.svg"]
    small = {size: r.png(icon, web / f"favicon-{size}.png", size) for size in (16, 32)}
    with Image.open(small[32]) as big, Image.open(small[16]) as little:
        big.save(web / "favicon.ico", sizes=[(16, 16), (32, 32)], append_images=[little])
    # iOS draws its own rounded corners, so the touch icon is an opaque square.
    touch = r.png(icon, work / "touch.png", 180)
    with Image.open(touch) as im:
        flat = Image.new("RGB", im.size, GRAPHITE_BOTTOM)
        flat.paste(im, mask=im.getchannel("A"))
        flat.save(web / "apple-touch-icon.png")


def build_social(m: Mark, r: Rasterizer, brand: Path, work: Path) -> None:
    social = brand / "social"
    jobs = (
        ("readme-banner-dark", readme_banner(m, DARK), 1600, 400),
        ("readme-banner-light", readme_banner(m, LIGHT), 1600, 400),
        ("github-social-preview", social_preview(m), 1280, 640),
    )
    for name, svg, w, h in jobs:
        tmp = r.png(svg, work / f"{name}.png", w, h)
        with Image.open(tmp) as im:
            im.convert("RGB").save(social / f"{name}.png")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--brand", type=Path, default=REPO / "brand", help="brand folder to write (default: repo brand/)")
    parser.add_argument("--app", type=Path, default=REPO / "App" / "Gauge", help="app folder whose icons to write")
    args = parser.parse_args(argv)
    mark = Mark()
    with tempfile.TemporaryDirectory(prefix="gauge-brand-") as tmp:
        work = Path(tmp)
        r = Rasterizer(work)
        svgs = build_svgs(mark, args.brand, args.app)
        master = build_pngs(svgs, r, args.brand)
        build_macos(svgs, r, args.brand, args.app, work, master)
        build_web(svgs, r, args.brand, work)
        build_social(mark, r, args.brand, work)
    print(f"Wrote brand assets to {args.brand} and app icons to {args.app} ({r.count} renders).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
