<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="brand/social/readme-banner-dark.png">
  <img alt="Gauge — Your Mac, at a glance." src="brand/social/readme-banner-light.png">
</picture>
</p>

Gauge is a free, open-source menu bar system monitor for macOS, written in Swift 6. It is built for Apple Silicon Macs running macOS 14 (Sonoma) or later.

**Website:** [keval6706.github.io/gauge](https://keval6706.github.io/gauge/)

<!-- Screenshot: add docs/images/screenshot.png and reference it here. -->
*Screenshot coming soon.*

## Features

- One menu bar item per statistic, each individually switchable in Settings, with a choice of five display styles (symbol and value, label and value, graph, ring or bar) and an optional red warning threshold.
- A popover per item built from shared native parts: a header, a live history graph and detail tiles, fitted to its content.
- **CPU:** total load, user/system history, per-core load and the top processes by CPU.
- **Memory:** memory used, a pressure graph, the App/Wired/Compressed breakdown, swap used and the top processes by memory.
- **Temperature and Fans:** the hottest CPU, GPU or SoC temperature and the fastest fan's speed, with grouped temperatures and every fan in the Sensors dropdown. Sensor names come from a table contributors extend per Mac model ([docs/SENSOR_LABELS.md](docs/SENSOR_LABELS.md)).
- **Network:** download and upload rates, a history graph, each Wi-Fi and Ethernet adapter and this session's totals. The Wi-Fi network name is optional and is the only thing that asks for Location permission. Optionally, your public IPv4 and IPv6 addresses with their location and provider.
- **Disk:** how full the startup disk is, read/write activity and every mounted volume. Off by default.
- **Battery:** charge, time remaining, health, cycle count and power details, on Macs with a battery.
- A System Settings–style window with a page per item: show or hide items, choose each item's style and warning, set the update interval (1, 2 or 5 seconds), the temperature unit (°C or °F) and launch at login, and choose whether to check for updates.
- **Native Apple look:** Gauge uses standard SwiftUI and AppKit controls, SF Symbols, system fonts, semantic system colors and materials. macOS itself draws the Settings window, its sidebar and toolbar, like System Settings. Light and Dark mode, accent color and accessibility settings (including Reduce Transparency and Increase Contrast) come from the system.

## Requirements

- Apple Silicon Mac (Intel is not supported)
- macOS 14 Sonoma or later
- To build from source: Xcode 26 or later (Xcode 27 is what CI and the maintainers use)

## Install

1. Download the latest `Gauge-X.Y.Z.dmg` from [GitHub Releases](../../releases).
2. Open the `.dmg` and drag **Gauge** into **Applications**.
3. Open Gauge from Applications. Its icon appears in the menu bar.

### First launch

Releases are signed with the Apple Developer ID of **WEED POS LLC** and notarized by Apple, so macOS shows that name as Gauge's developer (for example when you turn on Launch at Login). The first time you open Gauge, macOS asks whether to open an app downloaded from the internet. Click **Open**. You only see this once.

Releases before 1.0.0-beta.3 are not signed. If macOS says it "could not verify" one of those, click **Done**, open **System Settings > Privacy & Security**, and click **Open Anyway** next to the message about Gauge. Better still, download the latest release.

Every release is built by a public [GitHub Actions workflow](.github/workflows/release.yml) from the tagged source. You can also [build it yourself](#build-in-3-steps).

## Build in 3 steps

1. `git clone` this repository, then run `scripts/bootstrap.sh` (installs the optional lint tool through Homebrew; skip it if you only want to run the app).
2. `open App/Gauge.xcodeproj`
3. Choose the **Gauge** scheme and press **Run** (Cmd-R).

No tool other than Xcode is required to build and run. Tests run from the terminal with `swift test --package-path Packages/GaugeKit`.

## Privacy

Gauge has no telemetry: no analytics and no crash reporting. Your readings stay on your Mac. Logs go to the macOS unified log on your machine and are never uploaded.

Gauge keeps up to 30 days of readings for the items shown in the menu bar. They are stored in `~/Library/Application Support/<bundle id>/History.sqlite` on this Mac only, and are never uploaded or sent anywhere. History adds no network access. Settings → General → "Keep history" turns it off, which deletes the file (and its `-wal` and `-shm` files). "Clear History…" replaces the file with an empty one at any time. If history is off, Gauge creates no file.

Gauge makes only two kinds of network request, and both need your consent:

- **Update checks** by Sparkle: Gauge asks on its second launch whether to check automatically, and you can change it in Settings → General → Updates. A check downloads `appcast.xml` from GitHub and sends no system profile.
- **Public address lookup**, off by default: with Settings → Network → "Show public IP address" on, opening the Network dropdown sends one request over IPv4 and one over IPv6 to [freeipapi.com](https://freeipapi.com). Only when freeipapi.com can't answer over IPv6, Gauge asks [api64.ipify.org](https://www.ipify.org) for the IPv6 address alone. It contacts nothing else. Each service sees your public addresses, as any website does; the requests carry no identifier beyond a `Gauge/<version>` User-Agent. Gauge asks again only after your network changes, and never while the dropdown is closed.

## Contributing

Contributions are welcome, from sensor labels for your Mac model to whole new features. Start with [CONTRIBUTING.md](CONTRIBUTING.md), then see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/ADDING_A_FEATURE.md](docs/ADDING_A_FEATURE.md). Please follow the [Code of Conduct](CODE_OF_CONDUCT.md). Security issues go through [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)

Gauge uses these open-source packages:

- [Sparkle](https://github.com/sparkle-project/Sparkle) for update checks ([MIT-style licence](https://github.com/sparkle-project/Sparkle/blob/2.x/LICENSE)).
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) by Sindre Sorhus for the dropdown hotkeys and their shortcut recorder ([MIT](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/license)).
- [Lucide](https://lucide.dev) for the line icons of the menu bar items, the Settings sidebar and the Welcome window ([ISC](https://github.com/lucide-icons/lucide/blob/main/LICENSE)). Their outlines are in `GaugeIcon+Outlines.swift`, with the licence notice.
- [swift-collections](https://github.com/apple/swift-collections) and, for the `sensor-probe` tool only, [swift-argument-parser](https://github.com/apple/swift-argument-parser) by Apple (Apache 2.0).
