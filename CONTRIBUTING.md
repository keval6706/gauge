# Contributing to Gauge

Thanks for helping. This guide gets you from clone to pull request. By participating you agree to the [Code of Conduct](CODE_OF_CONDUCT.md).

## Setup

You need an Apple Silicon Mac on macOS 14+ and Xcode 26 or later.

```sh
git clone <your fork>
cd gauge
scripts/bootstrap.sh              # optional: installs SwiftLint via Homebrew
open App/Gauge.xcodeproj          # choose the Gauge scheme, press Run
```

The app is a thin Xcode target. Almost all code lives in the Swift package `Packages/GaugeKit`. Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) first.

## Run the tests

```sh
swift test --package-path Packages/GaugeKit
```

Tests use Swift Testing (`import Testing`). Tests that need real hardware (SMC, HID, Mach) are tagged `.hardware`; set `GAUGE_SKIP_HARDWARE=1` to skip them, as CI does on virtual machines. Pure logic and models driven by fake readers must be unit-tested. New code needs tests (aim for 80% coverage of readers, models and core logic; views are excluded).

## Lint and format

```sh
scripts/lint.sh
```

This runs the toolchain's `swift format lint --strict` (configured in `.swift-format`) and `swiftlint --strict` (configured in `.swiftlint.yml`). Fix formatting with `swift format format -i -r <path>`. Main rules: no force-unwrap or force-try outside tests, files of at most 400 lines, functions of at most 50 lines, `///` doc comments on every `public` symbol.

## Code guidelines

- Swift 6 language mode; keep strict concurrency clean.
- Prefer Apple frameworks and maintained packages (Foundation `FormatStyle`, Swift Charts, `swift-collections`) over hand-written code. Hand-write only what nothing maintained provides.
- Native look only: standard SwiftUI controls, SF Symbols, system fonts and semantic colors. No custom theming.
- Never copy code, assets, names or data from closed-source apps.
- Any new private or undocumented API must be isolated in `SystemKit`, fail gracefully, and be documented in [docs/PRIVATE_APIS.md](docs/PRIVATE_APIS.md).
- No network access, and no telemetry.

## Workflow

1. Fork and create a branch from `main` (for example `feat/gpu-feature`).
2. Make focused commits using [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `refactor:`, `docs:`, `test:`, `chore:`, `perf:`, `ci:`, for example `fix(cpu): clamp load to 100%`.
3. Add an entry under `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md). It is required for every user-visible change.
4. Make sure `swift test` and `scripts/lint.sh` pass, then open a pull request and fill in the checklist.
5. Pull requests are squash-merged, so the PR title should itself be a Conventional Commit.

## Good first issues

- Sensor labels for your Mac model (planned; use `swift run --package-path Packages/GaugeKit sensor-probe` to discover keys).
- A new feature module such as GPU or Bluetooth battery, following [docs/ADDING_A_FEATURE.md](docs/ADDING_A_FEATURE.md).
- Tests for untested edge cases, documentation fixes, accessibility improvements.

A good first issue is small, has a clear definition of done, names the files involved, and can be verified without special hardware. If you are unsure whether an idea fits, open an issue first.

## Reporting security problems

Do not use public issues; see [SECURITY.md](SECURITY.md).
