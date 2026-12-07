# Architecture

Gauge is a thin Xcode app target plus one local Swift package, `Packages/GaugeKit`, with a module per layer and per feature. SwiftPM target dependencies make the layering a compiler-enforced rule. The full rationale is in the [design spec](specs/2026-12-07-menubar-monitor-design.md).

## Layers

Dependencies point downward only.

```
┌──────────────────────────────────────────────────────────┐
│ App (Xcode target, App/Gauge)                            │  composition root: status items,
│                                                          │  popovers, Settings window
├──────────────────────────────────────────────────────────┤
│ GaugeFeatures  FeatureRegistry                           │  the only importer of features
├──────────────────────────────────────────────────────────┤
│ Feature modules   CPUFeature, MemoryFeature,             │  each = Reader + Model + Views,
│   SensorsFeature, NetworkFeature, DiskFeature,           │  never import each other
│   BatteryFeature                                         │
├──────────────────────────────────────────────────────────┤
│ GaugeUI    Feature protocol, MenuBar/ and Dropdown/      │  shared SwiftUI
│            parts (see "GaugeUI parts" below)             │
│ GaugeCore  Sampler, RingBuffer, Formatters, SettingsStore│  no SwiftUI/AppKit
│            FeatureID, MenuBarStyle, WarningRule,         │
│            SampleStatus, Log, PrivilegedOperations       │
├──────────────────────────────────────────────────────────┤
│ SystemKit  SMC, HID, Mach (CPU, processes), Memory,      │  the only layer that touches
│            Sensors, Network, Storage, Power              │
│ CPrivateHID  C target: private HID declarations          │  low-level system APIs
└──────────────────────────────────────────────────────────┘
```

Target dependencies in `Packages/GaugeKit/Package.swift`:

- `GaugeCore` depends only on `swift-collections` (`DequeModule`).
- `GaugeUI` depends on `GaugeCore`.
- `SystemKit` depends on `CPrivateHID` and links `SystemConfiguration` and `CoreWLAN`. `CPrivateHID` links `IOKit`.
- `CPUFeature`, `MemoryFeature`, `SensorsFeature`, `NetworkFeature`, `DiskFeature` and `BatteryFeature` each depend on `GaugeCore`, `GaugeUI` and `SystemKit`. `SensorsFeature` also bundles `SensorLabels.json` (see [SENSOR_LABELS.md](SENSOR_LABELS.md)); `NetworkFeature` links `CoreLocation`, used only for the opt-in Wi-Fi network name. `NetworkFeature` is also the only module that makes a network request of its own: with the opt-in `network.showPublicAddress` on, `FreeIPAPIClient` asks `https://free.freeipapi.com/api/v1/json` for the public address, once over IPv4 and once over IPv6 (an `NWConnection` with TLS and the IP version forced, 5 s timeout each), and, only when that IPv6 lookup fails, `IpifyClient` asks `https://api64.ipify.org/?format=json` over IPv6 for the address alone (`FallbackPublicAddress`). It contacts nothing else. `PublicAddressModel` asks only while the Network dropdown is open: on the first open and after a network change (primary interface or addresses, from the snapshots the feature already reads). Answers and failures are cached per network; a family that failed (both sources, for IPv6) is retried on an open only after a 10-minute cooldown. The Refresh action asks again at once, at most every 3 s. Answers are untrusted input: the HTTP status, `ipVersion` and address family are checked and text is capped. Apart from this and Sparkle's update check after consent, Gauge makes no network requests.
- `GaugeFeatures` depends on `GaugeUI` and every feature module, and holds `FeatureRegistry`.
- `sensor-probe` (executable) depends on `SystemKit` and `swift-argument-parser`.
- The package's library products are `GaugeCore`, `GaugeUI` and `GaugeFeatures`; the app target links exactly these three. Adding a feature therefore never changes the Xcode project.

### Features

`FeatureRegistry.makeAll()` creates the features in menu bar and sidebar order: CPU, Memory, Sensors (two items, Temperature and Fans), Network, Disk, Battery.

| Feature | Menu bar item ids | Shown by default |
|---|---|---|
| CPU | `cpu` | yes |
| Memory | `memory` | yes |
| Sensors | `temperature`, `fans` | Temperature yes, Fans no |
| Network | `network` | yes |
| Disk | `disk` | no |
| Battery | `battery` | only on a Mac with a battery; unavailable elsewhere |

An unavailable feature (for example Battery on a desktop Mac, or Sensors with no SMC or HID sensors) is never started and shows no status item.

### Dependency rules

1. Feature modules depend on `GaugeCore`, `GaugeUI` and `SystemKit`, and never on each other.
2. `GaugeCore` and `SystemKit` never import SwiftUI or AppKit.
3. Only `SystemKit` imports `IOKit` or `CPrivateHID`.
4. Only `GaugeFeatures` imports feature modules; the app sees features only as `any Feature`.
5. Everything is `internal` unless the next layer up needs it; every `public` symbol has a `///` doc comment.

## GaugeUI parts

Features describe; `GaugeUI` renders, so every feature looks the same. Features never draw their own menu bar label.

**`MenuBar/`** (who renders what: the app's `StatusBarController` hosts `LiveMenuBarLabel` in each status item).

- `MenuBarItem`: the feature's description of one item, plus a `reading` closure. `caption` is the short word above the value in Label & Value; `summary` is the sentence under "Show in Menu Bar" in Settings; `tint` colours the item's tile in Settings only, never the menu bar; `supportedStyles` lists the styles offered, the first being the default (a stored style not supported falls back to it); `widestValueText` is the widest value text, locale-formatted, from which the label's slot width is fixed; `warningRule` (an optional `WarningRule`) and `formatThreshold` drive the red warning and its Settings slider.
- `MenuBarReading`: the current value text, fraction, history and warning value.
- `MenuBarOptions`: the user's choices for the item (`style`, `showValue`, warning on/off and threshold), read from `SettingsStore`.
- `MenuBarLabel` / `LiveMenuBarLabel`: render an item's reading in one of five `MenuBarStyle` cases (`value`, `labelValue`, `graph`, `ring`, `bar`) using `Sparkline` and the meter views, in the menu bar's foreground colour (system red past a `WarningRule`), in a fixed-width slot sized from `widestValueText`.

**`Dropdown/`** (who renders what: a feature's `detailView` builds its dropdown from these; the app hosts it in the popover and adds the menu items below it).

- `DropdownContainer` (320 pt, pinned header, scrolling tiles, height capped to the visible screen via `\.dropdownVisibleHeight`, leaving room for the `\.dropdownMenuItemCount` menu items the app shows below it), `DropdownHeader` (with `StackedValue`), `Tile`.
- `LoadingIndicator`: the small spinner shown in place of a value or tile content while `LoadState` is `.loading`.
- `HistoryChart`, `MirroredChart`, `LegendRow` / `LegendItem`, `ProcessRow` with `ProcessIconCache`.
- `DropdownMenuItem` (returned by `Feature.menuItems`) and `MenuItemRow` (rendered by the app).
- `GaugeColor`: the one place that maps meanings (user load, download, memory pressure, ...) to system colours.

**`Settings/`** (who renders what: a feature's `settingsView` returns bare rows, which the app places in a "Dropdown" `Section` of the page's grouped `Form`; pickers use `SettingsPicker`).

- `SettingsPicker`: a pop-up button row, label leading and button trailing, laid out the same on every macOS.

The walkthrough for using these is in [ADDING_A_FEATURE.md](ADDING_A_FEATURE.md).

## Data flow

```
Sampler tick ──▶ Model.sample() ──▶ Reader.read() ──▶ pure calculator ──▶ Model state ──▶ View
 (main actor)    (main actor)       (background)       (snapshot diff)     (@Observable)   (SwiftUI)
```

Using the CPU feature as the example:

1. **Sampler** (`GaugeCore`). One shared timer fires every subscribed handler once on `start()` and then every `interval` (1, 2 or 5 seconds, from `SettingsStore`).
2. **Reader** (`CPUReading`, a `Sendable` protocol). Takes one snapshot of cumulative counters. The real `SystemCPUReader` calls `SystemKit`; tests inject a fake. Readers may block and throw.
3. **Pure calculation** (`cpuUsage(from:to:processLimit:)`). Turns two snapshots into load figures. It has no side effects and is unit-tested directly.
4. **Model** (`CPUModel`, `@MainActor @Observable`). Holds the latest value, a `RingBuffer` history and a `SampleStatus`.
5. **Views** (`CPUDetailView` and its tiles) render the model and never read the system themselves. The menu bar label is the shared `MenuBarLabel`, fed by the item's `MenuBarReading`.

### Errors and status

Readers throw typed errors (`SystemKitError`). Models catch them, keep the last good value, and expose a `SampleStatus`: `.ok`, `.stale` (a read failed or nothing has been read yet) or `.unavailable` (repeated failures, or the first read failed). Views show "—" and dim when data is unavailable, and a small spinner while nothing has arrived yet; `LoadState(status:hasData:)` tells the two apart. Nothing crashes.

## Threading model

- The UI, `Feature` objects, models and the `Sampler` are all `@MainActor`. `Sampler` runs one `Task` loop on the main actor.
- Blocking reads run off the main actor (`Task.detached(priority: .utility)` inside the model), return a `Sendable` snapshot, and the model assigns its state back on the main actor.
- Expensive reads happen only when needed: `CPUModel.includeProcesses` is switched on by `detailDidOpen()` and off by `detailDidClose()`, so process enumeration runs only while the popover is open.
- Features show data promptly instead of waiting for the next tick; see [ADDING_A_FEATURE.md](ADDING_A_FEATURE.md#lifecycle).
- The package builds in Swift 6 language mode with strict concurrency; shared types are `Sendable` or main-actor isolated.

## App layer

`App/Gauge` is the composition root:

- `AppDelegate` creates the `SettingsStore`, the features from `FeatureRegistry.makeAll()` (in `GaugeFeatures`), the `Sampler` and the `StatusBarController`, and starts sampling after launch.
- `StatusBarController` creates one `NSStatusItem` per enabled `MenuBarItem` of every available feature, each opening its feature's `detailView` in a transient `NSPopover`. It starts a feature when its first item is shown, stops it when its last item is hidden, and forwards popover show/close to `detailDidOpen()` / `detailDidClose()`. `NSStatusItem` and `NSPopover` are used instead of SwiftUI `MenuBarExtra` because scenes cannot be generated from an array and give no open/close callbacks.
- When no feature item is shown, `StatusBarController` shows one fallback status item (`FallbackStatusItem`, a gauge SF Symbol) whose standard menu offers **Gauge Settings…** and **Quit Gauge**, so the user is never locked out. Reopening the app (Finder, Spotlight) also opens Settings (`AppDelegate.applicationShouldHandleReopen`).
- SwiftUI's `openSettings` action exists only in a view's environment. AppKit callers use `StatusBarController.openSettings()`, which bumps an observable `SettingsOpener`; an invisible `SettingsOpenerView`, kept inside a status item button, reacts by calling `openSettings`. `SettingsActivation` makes the window come to the front.
- `SettingsView` and its panes follow the System Settings layout, and macOS draws the window, the sidebar, its selection and the toolbar on every supported version (no `#available` branches). The window is a standard SwiftUI `Settings` scene of fixed size (about 780 × 580, `windowResizability(.contentSize)`), holding a `NavigationSplitView`: a `List(selection:)` in `.listStyle(.sidebar)`, 214 pt wide, with no sidebar toggle, and the selected page as the detail. `SettingsWindowTracker` gives the window an empty unified toolbar (a `Settings` window has none of its own), so the sidebar runs full height with the window buttons in it and the toolbar shows only the page's `navigationTitle`. The sidebar has General, a "Menu Bar Items" section with one row per item ("Off" as the row's badge when the item is hidden) and a "Gauge" section with About. A page is always selected.

  Every page is a `Form` with `.formStyle(.grouped)`. Its first section is a `SettingsPageHeader`: the page's icon tile, name and one-line description, centred, from `SettingsPageAppearance`, which also gives the sidebar rows their icons and colours. Item pages follow with a "Show in Menu Bar" section (bound to `item.<id>.enabled`), a "Menu Bar Style" section (the `MenuBarPreview` strip and `StylePicker` tiles in one row, then the value and warning rows) and a "Dropdown" section whose rows come from `Feature.settingsView`.

## Settings keys

`SettingsStore` wraps `UserDefaults`. Per-item keys are `item.<id>.enabled` and `item.<id>.style`, where `<id>` is the `MenuBarItem.id`. Per-item options add `item.<id>.showValue`, `item.<id>.warning.enabled` and `item.<id>.warning.threshold`; stored raw values never change (`MenuBarStyle.value` keeps `"value"`), unknown styles fall back to the item's default and missing keys to the item's defaults. Global keys: `sampling.intervalSeconds` and `display.temperatureUnit` (the Temperature unit picker in General).

Feature keys (they never change once shipped):

- CPU: `cpu.showCores`, `cpu.topProcessCount`.
- Memory: `memory.topProcessCount`.
- Sensors: `sensors.hiddenGroups` (an array of hidden category raw values) and `sensors.showFans`.
- Network: `network.showWiFiName` (default off; switching it on is the only thing that asks for Location permission) `network.showInactiveAdapters` (default on) and `network.showPublicAddress` (default off; when on, opening the dropdown sends the public-address lookup to freeipapi.com, and to api64.ipify.org for the IPv6 address only when freeipapi.com can't answer; these are the only requests the feature makes).
- Disk and Battery: no keys of their own beyond the per-item `item.disk.*` and `item.battery.*` keys.
- Updates: Gauge stores no `updates.*` keys. The automatic-check choice and the last check date are Sparkle's own defaults (`SUEnableAutomaticChecks`, `SULastCheckTime`) in Gauge's domain, written only through Sparkle; Info.plist sets neither, so Sparkle asks on the second launch.

## Privileged helper seam

`GaugeCore.PrivilegedOperations` is a protocol with a `NoPrivilegedOperations` implementation that offers nothing. A future root helper would implement it without touching feature modules. None ships today.

One known use case: Gauge runs unprivileged, and `proc_pid_rusage` fails for processes of other users and the system, so the CPU popover's Top Processes lists only the user's own processes (its footer says so). A full process list needs the helper.

## Native look

All UI uses standard SwiftUI and AppKit controls, SF Symbols, system fonts and semantic colors. See [ADDING_A_FEATURE.md](ADDING_A_FEATURE.md#native-look).

Where the [native UI spec](specs/2026-12-07-native-ui-design.md) and the code differ, the code follows later user rulings: the Settings sidebar ends with a "Gauge" section holding an About row, and the Ring style is 15 pt across, not 16 pt.
