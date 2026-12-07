<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/social/readme-banner-dark.png">
  <img alt="Gauge — Your Mac, at a glance." src="brand/social/readme-banner-light.png">
</picture>
</p>

Gauge is a free, open-source menu bar system monitor for macOS, written in Swift 6. It is built for Apple Silicon Macs running macOS 14 (Sonoma) or later.

<!-- Screenshot: add docs/images/screenshot.png and reference it here. -->
*Screenshot coming soon.*

## Features

- One menu bar item per statistic, each individually switchable in Settings, with a choice of five display styles (symbol and value, label and value, graph, ring or bar) and an optional red warning threshold.
- A popover per item built from shared native parts: a header, a live history graph and detail tiles, fitted to its content.
- **Available now:** CPU load, with per-core load and the top processes by CPU while the popover is open.
- **Planned:** memory, temperatures and fans, network, disk and battery. See the [design](docs/specs/2026-12-07-menubar-monitor-design.md).
- A System Settings–style window with a page per item: toggle items, choose each item's style and the update interval (1, 2 or 5 seconds), launch at login. (A temperature unit choice arrives with the temperature features.)
- **Native Apple look:** Gauge uses standard SwiftUI and AppKit controls, SF Symbols, system fonts, semantic system colors and materials. Settings follows the System Settings layout, with a Liquid Glass window on macOS 26 and later. Light and Dark mode, accent color and accessibility settings (including Reduce Transparency and Increase Contrast) come from the system.

## Requirements

- Apple Silicon Mac (Intel is not supported)
- macOS 14 Sonoma or later
- To build from source: Xcode 26 or later (Xcode 27 is what CI and the maintainers use)

## Install

Pre-built releases are not published yet. When they are, they will be unsigned (the project has no Apple Developer account yet), so macOS will refuse the first launch. To open the app anyway:

1. Try to open Gauge once and dismiss the warning.
2. Open **System Settings > Privacy & Security**, scroll to the Security section, and click **Open Anyway** next to Gauge.
3. Confirm in the dialog that follows.

## Build in 3 steps

1. `git clone` this repository, then run `scripts/bootstrap.sh` (installs the optional lint tool through Homebrew; skip it if you only want to run the app).
2. `open App/Gauge.xcodeproj`
3. Choose the **Gauge** scheme and press **Run** (Cmd-R).

No tool other than Xcode is required to build and run. Tests run from the terminal with `swift test --package-path Packages/GaugeKit`.

## Privacy

Gauge has no telemetry: no analytics and no crash reporting. Everything stays on your Mac. The only network traffic Gauge will ever make is an update check, once update support (Sparkle) lands in the next plan; until then Gauge makes no network connections at all. Logs go to the macOS unified log on your machine and are never uploaded.

## Contributing

Contributions are welcome, from sensor labels for your Mac model to whole new features. Start with [CONTRIBUTING.md](CONTRIBUTING.md), then see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/ADDING_A_FEATURE.md](docs/ADDING_A_FEATURE.md). Please follow the [Code of Conduct](CODE_OF_CONDUCT.md). Security issues go through [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
