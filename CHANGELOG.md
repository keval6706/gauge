# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Brand identity: app icon (layered Liquid Glass `.icon` for macOS 26 and later, asset-catalog icon as the macOS 14 and 15 fallback), README banner and a single-colour menu bar mark for the fallback status item.
- Repository foundation: MIT license, `GaugeKit` Swift package (Swift 6 mode, macOS 14+, Apple Silicon only) and an Xcode app target.
- `GaugeCore`: ring buffer, Foundation-based formatters, shared `Sampler`, `UserDefaults`-backed `SettingsStore`, `FeatureID`, `MenuBarStyle`, `SampleStatus`, `Log` and the `PrivilegedOperations` seam.
- `SystemKit`: SMC connection and value decoding, Apple Silicon HID temperature sensors (via `CPrivateHID`), per-core CPU ticks and per-process CPU times, and the `sensor-probe` command-line tool.
- `GaugeUI`: `Feature` protocol, `MenuBarItem`, sparkline, ring and bar meters.
- `CPUFeature` (`CPUMonitor`): CPU load, per-core load and top processes (the user's own processes; the popover says so), the reference feature template. Data appears as soon as an item or popover is shown.
- `GaugeFeatures`: the feature registry as a package product. The app links only `GaugeCore`, `GaugeUI` and `GaugeFeatures`, so adding a feature never edits the Xcode project; tests check that feature and menu bar item ids are unique.
- Menu bar app shell: one status item per enabled item, popover detail views and a System Settings-style settings window.
- No lockout: with every item hidden, a single Gauge menu bar icon offers Settings and Quit, and reopening the app from Finder or Spotlight opens Settings.
- String Catalogs per module (`GaugeUI`, `CPUFeature`), looked up with `bundle: .module`, including accessibility and chart labels.
- Lint configuration (`swift format`, SwiftLint with required doc comments on public symbols), `scripts/bootstrap.sh`, `scripts/lint.sh`, a GitHub Actions workflow (test, build, lint) and Dependabot for GitHub Actions and Swift packages.
- Native UI: the shared `MenuBarLabel` renders every menu bar item in five styles (Symbol & Value, Label & Value, Graph, Ring, Bar) in a fixed-width slot, and turns system red past an optional per-item `WarningRule` threshold.
- Native UI: shared dropdown parts in `GaugeUI` (`DropdownContainer`, `DropdownHeader`, `Tile`, `HistoryChart`, `MirroredChart`, `LegendRow`, `ProcessRow`, `MenuItemRow`, `GaugeColor`); dropdowns fit their content and scroll on small screens.
- Feature contract: `MenuBarItem` gains `summary`, `widestValueText`, `warningRule` and `formatThreshold`; `Feature` gains `menuItems`, and `settingsView` now supplies rows for the page's "Dropdown" group.
- CPU dropdown rebuilt as the reference feature, with chip name, user/system history, per-core bars, top processes, "Open Activity Monitor…" and options (`CPUPreferences`).
- Settings window follows System Settings: a page per item with a picture-tile Menu Bar Style picker, "Show in Menu Bar" and warning controls.
- Settings window in Liquid Glass on macOS 26 and later: a translucent window with a floating glass sidebar panel, the page title in the content and translucent cards. macOS 14–15 get a classic layout with the same page title and opaque cards. Both honour Reduce Transparency and Increase Contrast.
- Settings parts in `GaugeUI`: `SettingsRows` stacks a group's rows with hairline separators, and `SettingsPicker` lays out a pop-up button row the same on every macOS. A feature's `settingsView` returns bare rows, one per top-level view.
- Loading spinners: while the first data is on its way (for example the first CPU sample, which is only a baseline), the dropdown header, tiles and legend show a small `LoadingIndicator` or stay empty instead of "—", derived with `LoadState`.
- The Ring menu bar style is 15 pt across, matching the neighbouring status bar icons.
- Contributor documentation: README, contributing guide, code of conduct, security policy, architecture, "adding a feature" and private API notes, and GitHub issue and pull request templates.
