# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Repository foundation: MIT license, `GaugeKit` Swift package (Swift 6 mode, macOS 14+, Apple Silicon only) and an Xcode app target.
- `GaugeCore`: ring buffer, Foundation-based formatters, shared `Sampler`, `UserDefaults`-backed `SettingsStore`, `FeatureID`, `MenuBarStyle`, `SampleStatus`, `Log` and the `PrivilegedOperations` seam.
- `SystemKit`: SMC connection and value decoding, Apple Silicon HID temperature sensors (via `CPrivateHID`), per-core CPU ticks and per-process CPU times, and the `sensor-probe` command-line tool.
- `GaugeUI`: `Feature` protocol, `MenuBarItem`, sparkline, ring and bar meters, and selectable menu bar display styles.
- `CPUFeature` (`CPUMonitor`): CPU load, per-core load and top processes, the reference feature template.
- `GaugeFeatures`: the feature registry as a package product. The app links only `GaugeCore`, `GaugeUI` and `GaugeFeatures`, so adding a feature never edits the Xcode project; tests check that feature and menu bar item ids are unique.
- Menu bar app shell: one status item per enabled item, popover detail views and a System Settings-style settings window.
- No lockout: with every item hidden, a single Gauge menu bar icon offers Settings and Quit, and reopening the app from Finder or Spotlight opens Settings.
- String Catalogs per module (`GaugeUI`, `CPUFeature`), looked up with `bundle: .module`, including accessibility and chart labels.
- Lint configuration (`swift format`, SwiftLint), `scripts/bootstrap.sh`, `scripts/lint.sh` and a GitHub Actions workflow (test, build, lint).
- Contributor documentation: README, contributing guide, code of conduct, security policy, architecture, "adding a feature" and private API notes, and GitHub issue and pull request templates.

### Fixed

- Keep status items and HID clients alive and released correctly (status item leak, HID client lifetime).
- Guard formatters against overflow and unit-boundary rounding.
- Stop the sampler loop on deinit and make timing tests deterministic.
- Keep SMC key decoding lossless.
