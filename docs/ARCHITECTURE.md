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
│ Feature modules   CPUFeature  (more to come)             │  each = Reader + Model + Views,
│                                                          │  never import each other
├──────────────────────────────────────────────────────────┤
│ GaugeUI    Feature protocol, MenuBarItem, Sparkline,     │  shared SwiftUI
│            MeterRing, MeterBar                           │
│ GaugeCore  Sampler, RingBuffer, Formatters, SettingsStore│  no SwiftUI/AppKit
│            FeatureID, MenuBarStyle, SampleStatus, Log,   │
│            PrivilegedOperations                          │
├──────────────────────────────────────────────────────────┤
│ SystemKit  SMC, HIDSensors, HostCPU, Processes           │  the only layer that touches
│ CPrivateHID  C target: private HID declarations          │  low-level system APIs
└──────────────────────────────────────────────────────────┘
```

Target dependencies in `Packages/GaugeKit/Package.swift`:

- `GaugeCore` depends only on `swift-collections` (`DequeModule`).
- `GaugeUI` depends on `GaugeCore`.
- `SystemKit` depends on `CPrivateHID`. `CPrivateHID` links `IOKit`.
- `CPUFeature` depends on `GaugeCore`, `GaugeUI` and `SystemKit`.
- `GaugeFeatures` depends on `GaugeUI` and every feature module, and holds `FeatureRegistry`.
- `sensor-probe` (executable) depends on `SystemKit` and `swift-argument-parser`.
- The package's library products are `GaugeCore`, `GaugeUI` and `GaugeFeatures`; the app target links exactly these three. Adding a feature therefore never changes the Xcode project.

### Dependency rules

1. Feature modules depend on `GaugeCore`, `GaugeUI` and `SystemKit`, and never on each other.
2. `GaugeCore` and `SystemKit` never import SwiftUI or AppKit.
3. Only `SystemKit` imports `IOKit` or `CPrivateHID`.
4. Only `GaugeFeatures` imports feature modules; the app sees features only as `any Feature`.
5. Everything is `internal` unless the next layer up needs it; every `public` symbol has a `///` doc comment.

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
5. **Views** (`CPUMenuBarLabel`, `CPUDetailView`). Render the model and never read the system themselves.

### Errors and status

Readers throw typed errors (`SystemKitError`). Models catch them, keep the last good value, and expose a `SampleStatus`: `.ok`, `.stale` (a read failed or nothing has been read yet) or `.unavailable` (repeated failures, or the first read failed). Views show "—" and dim when data is unavailable; nothing crashes.

## Threading model

- The UI, `Feature` objects, models and the `Sampler` are all `@MainActor`. `Sampler` runs one `Task` loop on the main actor.
- Blocking reads run off the main actor (`Task.detached(priority: .utility)` inside the model), return a `Sendable` snapshot, and the model assigns its state back on the main actor.
- Expensive reads happen only when needed: `CPUModel.includeProcesses` is switched on by `detailDidOpen()` and off by `detailDidClose()`, so process enumeration runs only while the popover is open.
- Features show data promptly: `start(sampler:)` resets the model's previous snapshot and samples at once, and `detailDidOpen()` samples at once, instead of waiting for the next tick.
- The package builds in Swift 6 language mode with strict concurrency; shared types are `Sendable` or main-actor isolated.

## App layer

`App/Gauge` is the composition root:

- `AppDelegate` creates the `SettingsStore`, the features from `FeatureRegistry.makeAll()` (in `GaugeFeatures`), the `Sampler` and the `StatusBarController`, and starts sampling after launch.
- `StatusBarController` creates one `NSStatusItem` per enabled `MenuBarItem` of every available feature, each opening its feature's `detailView` in a transient `NSPopover`. It starts a feature when its first item is shown, stops it when its last item is hidden, and forwards popover show/close to `detailDidOpen()` / `detailDidClose()`. `NSStatusItem` and `NSPopover` are used instead of SwiftUI `MenuBarExtra` because scenes cannot be generated from an array and give no open/close callbacks.
- When no feature item is shown, `StatusBarController` shows one fallback status item (`FallbackStatusItem`, a gauge SF Symbol) whose standard menu offers **Gauge Settings…** and **Quit Gauge**, so the user is never locked out. Reopening the app (Finder, Spotlight) also opens Settings (`AppDelegate.applicationShouldHandleReopen`).
- SwiftUI's `openSettings` action exists only in a view's environment. AppKit callers use `StatusBarController.openSettings()`, which bumps an observable `SettingsOpener`; an invisible `SettingsOpenerView`, kept inside a status item button, reacts by calling `openSettings`. `SettingsActivation` makes the window come to the front.
- `SettingsView` and its panes follow the System Settings pattern (sidebar list, grouped `Form`). The window is a standard SwiftUI `Settings` scene.

## Settings keys

`SettingsStore` wraps `UserDefaults`. Per-item keys are `item.<id>.enabled` and `item.<id>.style`, where `<id>` is the `MenuBarItem.id`. Global keys: `sampling.intervalSeconds` and `display.temperatureUnit` (stored, but its picker is hidden until a feature shows temperatures).

## Privileged helper seam

`GaugeCore.PrivilegedOperations` is a protocol with a `NoPrivilegedOperations` implementation that offers nothing. A future root helper would implement it without touching feature modules. None ships today.

One known use case: Gauge runs unprivileged, and `proc_pid_rusage` fails for processes of other users and the system, so the CPU popover's Top Processes lists only the user's own processes (its footer says so). A full process list needs the helper.

## Native look

All UI uses standard SwiftUI and AppKit controls, SF Symbols, system fonts and semantic colors. See [ADDING_A_FEATURE.md](ADDING_A_FEATURE.md#native-look).
