# Open-Source macOS Menu Bar System Monitor — Design

- **Date:** 2026-12-07
- **Status:** Approved 2026-12-07
- **Name:** `Gauge` (accepted default; rename before first public release if desired)
- **License:** MIT

---

## 1. Intent

Build a free, open-source system monitor: a native macOS menu bar app that shows live system statistics (CPU, memory, temperatures, fans, network, disk, battery) with detail dropdowns.

**Why it exists:** the project is meant to be **open source and grown by contributors**. The most important property is therefore not any single feature but a **codebase that a newcomer can understand, build, test and extend** — following standard Swift/macOS practice so nothing about the structure surprises an experienced Mac developer.

**Prior work:** a working C prototype (`smcdump`, kept outside this repository) proved SMC key enumeration (3,514 keys) and Apple Silicon HID temperature sensors (46 sensors) on an M4 Max. Its logic is ported into this project; the prototype itself is not shipped.

## 2. Goals, non-goals, anti-goals

### Goals (v1)
1. Menu bar items, each individually toggleable, for: **CPU %**, **memory pressure**, **hottest temperature**, **fan RPM**, **network up/down**, **battery %**, **disk activity** (off by default). A feature may contribute more than one item: Sensors contributes *Temperature* and *Fans*, which share the Sensors dropdown.
2. A dropdown per item with a short live history graph and detail:
   - CPU — per-core load, top 5 processes by CPU
   - Memory — used/wired/compressed/app breakdown, pressure, swap, top 5 processes by memory
   - Sensors — temperatures grouped by category, fan speeds (actual/min/max)
   - Network — per-interface throughput, current up/down rate
   - Disk — space per mounted volume, read/write activity
   - Battery — charge, health, cycle count, charging state, time remaining
3. Settings window: toggle items, choose update interval (1/2/5 s), temperature unit (°C/°F), launch at login.
4. A contributor can **add a new stat by adding one module folder and one registration line**, with no Xcode project file edits.
5. All non-UI logic is unit-tested and runs with `swift test` from the terminal and in CI.

### Non-goals (v1) — deferred, with a reserved seam
- Fan control, `powermetrics` power readings, per-process network usage — all require a **privileged root helper**. Architecture reserves a `PrivilegedHelper` boundary (§5.6) but v1 ships none.
- Long-term history database (v1 history is in-memory only, last ~10 minutes).
- Weather, calendar, world clocks, Bluetooth device batteries, GPU usage. (GPU is the expected first contributor module.)
- Intel Macs and macOS < 14.
- Sensor names for every Mac model (see §5.4 — v1 ships a curated map for a few models plus a generic fallback).

### Anti-goals — failure even if it technically works
- **Telemetry or any network traffic** other than the update check. No analytics, no crash upload. Update checks use Sparkle's standard consent: the user is asked once (second launch) whether to check automatically; a Settings toggle and a "Check for Updates…" menu command are always available. Nothing is sent before consent besides a manual check.
- **Monitoring itself being a resource hog.** Budget: < 1% average CPU and < 60 MB RSS at a 2 s interval with all items on.
- **Copying other apps** — no code, assets, names, or data from closed-source monitors (including encrypted sensor "recipes"). Sensor labels are derived independently.
- **Structure that requires special tools to build.** Clone → open in Xcode → Run must work.

## 3. Constraints
- Apple Silicon only, **macOS 14 Sonoma minimum** (enables `@Observable`, `SMAppService`, Swift Charts, SwiftUI `openSettings`).
- Swift 6 language mode with **strict concurrency** on all targets.
- Toolchain at time of writing: Xcode 27.2 / Swift 6.4. Minimum supported for contributors: **Xcode 26** (Swift 6.2); CI uses Xcode 27.
- Not sandboxed (SMC and HID access require it); distributed outside the Mac App Store.
- Uses one **private API family** (`IOHIDEventSystemClient*` for Apple Silicon temperatures). It must be isolated in one module, documented, and fail gracefully (feature hidden, no crash) if Apple removes it.
- Prefer Apple frameworks and well-maintained packages over hand-written code (Foundation FormatStyle, Swift Charts, `apple/swift-collections`); hand-write only what no maintained API covers (SMC, HID, Mach). Third-party runtime dependencies in v1: **Sparkle** (updates) and Apple's **swift-collections**. Dev-only tools (SwiftLint, swift-format) are optional for contributors and enforced in CI.

## 4. Approaches considered

| | Approach | Trade-offs | Decision |
|---|---|---|---|
| **A** | Thin Xcode app target + one local Swift package (`Packages/GaugeKit`) containing a module per feature | Feature isolation enforced by the compiler; `swift test` works headless; adding a module touches no `.pbxproj`; needs only Xcode. | **Chosen** |
| B | SwiftPM modules + XcodeGen/Tuist-generated project | Zero `.pbxproj` conflicts, but every contributor must install an extra tool before the app opens. | Rejected — newcomer friction |
| C | Single Xcode project, groups per feature | Simplest start, but no enforced boundaries, tests need Xcode, `.pbxproj` conflicts grow. | Rejected — decays as contributors join |

The user delegated this choice; A was picked as the current standard for open-source Mac apps.

## 5. Architecture

### 5.1 Layers (dependencies point downward only)

```
┌─────────────────────────────────────────────────────────┐
│ App (Xcode target)                                      │  composition root: NSStatusItems,
│                                                         │  popovers, Settings window, Sparkle
├─────────────────────────────────────────────────────────┤
│ GaugeFeatures  FeatureRegistry                          │  the only importer of feature modules
├─────────────────────────────────────────────────────────┤
│ Feature modules  CPUFeature  MemoryFeature  SensorsFeature│  each = Reader + Model + Views
│                  NetworkFeature DiskFeature BatteryFeature│  never import each other
├─────────────────────────────────────────────────────────┤
│ GaugeUI     shared SwiftUI: sparkline, bar, menu bar label│
│ GaugeCore   Feature protocol, Sampler, RingBuffer,        │
│             formatters, Settings store                    │
├─────────────────────────────────────────────────────────┤
│ SystemKit   Swift wrappers: SMC, HIDSensors, Mach host,   │  the only place that touches
│             proc_*, sysctl, IOKit registry, IOPS          │  low-level/system APIs
│ CPrivateHID C target: header-only private HID decls      │
└─────────────────────────────────────────────────────────┘
```

Rules (enforced by SwiftPM target dependencies):
- Feature modules depend on `GaugeCore`, `GaugeUI`, `SystemKit` — **never on each other**.
- `GaugeCore` and `SystemKit` import no SwiftUI.
- Only `SystemKit` imports `IOKit` / `CPrivateHID`.

### 5.2 Core abstractions (`GaugeCore` for data types; `Feature` protocol lives in `GaugeUI` because it references SwiftUI views)

```swift
/// One pluggable stat. Implemented once per feature module.
@MainActor
public protocol Feature: AnyObject {
    static var id: FeatureID { get }           // stable string, used for settings keys
    static var displayName: LocalizedStringResource { get }
    var isAvailable: Bool { get }              // false hides it (e.g. no battery on a Mac mini)
    var menuBarItems: [MenuBarItem] { get }    // ≥1; each has its own id, default-enabled flag
                                               // and label view; all open this feature's detailView
    func detailDidOpen(); func detailDidClose() // drives "expensive reads only while open"
    func start(sampler: Sampler)               // subscribe to ticks
    func stop()
    associatedtype Label: View; associatedtype Detail: View; associatedtype Settings: View
    @ViewBuilder var detailView: Detail { get }
    @ViewBuilder var settingsView: Settings { get }
}
```

- **Reader** (per feature, `Sendable` struct) — a pure "take one sample" function behind a protocol, e.g. `protocol CPUReading: Sendable { func read() throws -> CPUSnapshot }`. Real implementation calls `SystemKit`; tests inject a fake. Rates (CPU %, network bytes/s) are computed from two snapshots by a **pure function** that is unit-tested.
- **Model** (per feature, `@MainActor @Observable`) — holds latest value + `RingBuffer` history; views observe it.
- **Sampler** — one shared timer (`AsyncStream` of ticks at the user's interval). Features with expensive reads (process lists) sample **only while their dropdown is open**. Reads run off the main actor; results hop to the model on the main actor.
- **RingBuffer<T>** — fixed capacity (default 300 samples) value type.
- **SettingsStore** — thin wrapper over `UserDefaults`, keys namespaced by `FeatureID`.

### 5.3 Registration
`FeatureRegistry` in the package target `GaugeFeatures` (`Packages/GaugeKit/Sources/GaugeFeatures/FeatureRegistry.swift`) holds the only list of features. `GaugeFeatures` is the only module that imports feature modules; the app links just the `GaugeCore`, `GaugeUI` and `GaugeFeatures` products, so adding a feature never edits the Xcode project:
```swift
@MainActor public static func makeAll() -> [any Feature] {
    [CPUMonitor(), MemoryMonitor(), SensorsMonitor(), NetworkMonitor(), DiskMonitor(), BatteryMonitor()]
}
```
Adding a feature = new folder in `Packages/GaugeKit/Sources/<Name>Feature`, its target (and test target) in `Package.swift` plus an entry in the `GaugeFeatures` target's dependencies, and one line here.

**Menu bar presentation (builder-check decision):** the app layer uses AppKit **`NSStatusItem` + `NSPopover` hosting SwiftUI** (`NSHostingView`), driven by iterating the registry — not SwiftUI `MenuBarExtra`. Reasons: `MenuBarExtra` scenes cannot be generated from an array (breaks the one-line registration goal) and give no open/close callbacks (needed for on-demand sampling). Each `MenuBarItem` gets one status item with a stable `autosaveName` so macOS remembers ⌘-drag order. Settings keys: `item.<itemID>.enabled`. This is the same pattern used by other mature menu bar monitors.

Adding a feature therefore means: (1) a module folder, (2) target entries in `Package.swift` (feature target, test target, `GaugeFeatures` dependency), (3) one line in `FeatureRegistry.swift`. `ADDING_A_FEATURE.md` documents all three.

### 5.4 Sensors and labelling
- `SystemKit.SMC` — Swift port of `smcdump/src/smc.c` + `decode.c` (key enumeration, key info, read, type decoding).
- `SystemKit.HIDSensors` — Swift port of `smcdump/src/hid.c` via `CPrivateHID`.
- `SensorsFeature` merges both into `[Sensor(id, rawKey, category, value, unit)]`.
- **Labelling:** a bundled `SensorLabels.json` maps raw keys/names → human label + category, per model identifier (`hw.model`), with a generic fallback by prefix (e.g. `PMU tdie*` → "CPU Die n", `T*` SMC keys → "Other"). v1 ships entries for the maintainer's Mac16,5 only; adding a model is a **JSON-only contribution** with a documented method (watch keys under load with a bundled `scripts/sensor-probe` CLI — the evolved `smcdump`).
- "Hottest temperature" menu bar value = max over sensors in category CPU/GPU/SoC.

### 5.5 Data sources per feature (all public APIs unless noted)
| Feature | Source |
|---|---|
| CPU | `host_processor_info` (per-core ticks), `proc_listallpids` + `proc_pid_rusage` (top processes; without privileges `proc_pid_rusage` fails for other users' and system processes, so the list covers the user's own processes only and the popover says so) |
| Memory | `host_statistics64(HOST_VM_INFO64)`, `sysctl vm.swapusage`, `kern.memorystatus_vm_pressure_level` |
| Sensors | SMC via `AppleSMC` user client (undocumented but stable since 2006); HID temps (**private**) |
| Network | `getifaddrs` `if_data` byte counters |
| Disk | `URL.resourceValues` volume capacity; IOKit `IOBlockStorageDriver` statistics for read/write |
| Battery | `IOPSCopyPowerSourcesInfo`, `AppleSmartBattery` registry properties |

### 5.6 Reserved seam: privileged helper (post-v1)
`GaugeCore` defines `protocol PrivilegedOperations` (e.g. `setFanTarget`, `powerMetrics`, and a full process list that includes other users' and system processes). v1 ships a `NoPrivilegedOperations` implementation. A later `Helper/` target (LaunchDaemon via `SMAppService`, XPC with code-signing requirement checks) will implement it without touching feature modules.

### 5.7 Error handling
- Readers `throw` typed errors (`SystemKitError`). Models catch, keep the last good value, and expose `status: .ok / .stale / .unavailable`. UI shows "—" for unavailable, never crashes.
- Logging via `os.Logger` with subsystem = bundle id, category = feature id. No logs leave the machine.

## 6. Repository layout

```
gauge/
├── App/
│   ├── Gauge.xcodeproj
│   └── Gauge/                    # folder-synchronized group
│       ├── GaugeApp.swift        # @main, Settings scene (status items: NSStatusItem, see §5.3)
│       ├── Updates/              # Sparkle wiring
│       ├── Resources/            # Assets.xcassets, Localizable.xcstrings
│       ├── Info.plist
│       └── Gauge.entitlements
├── Packages/
│   └── GaugeKit/
│       ├── Package.swift
│       ├── Sources/
│       │   ├── CPrivateHID/      # include/CPrivateHID.h + module map
│       │   ├── SystemKit/        # SMC/, HID/, Mach/, IOKit/
│       │   ├── GaugeCore/
│       │   ├── GaugeUI/
│       │   ├── GaugeFeatures/    # FeatureRegistry: the only importer of feature modules
│       │   ├── CPUFeature/       # Reader/, Model/, Views/
│       │   ├── MemoryFeature/
│       │   ├── SensorsFeature/   # + Resources/SensorLabels.json
│       │   ├── NetworkFeature/
│       │   ├── DiskFeature/
│       │   ├── BatteryFeature/
│       │   └── sensor-probe/     # executable target: contributor CLI
│       └── Tests/
│           ├── SystemKitTests/   # decoding (ported smcdump tests)
│           ├── GaugeCoreTests/
│           └── <Name>FeatureTests/ … one per feature
├── docs/
│   ├── ARCHITECTURE.md
│   ├── ADDING_A_FEATURE.md       # step-by-step, with a worked example
│   ├── ADDING_SENSOR_LABELS.md
│   ├── PRIVATE_APIS.md           # what we use, why, fallback behaviour
│   └── specs/                    # design docs (this file)
├── scripts/
│   ├── bootstrap.sh              # installs optional lint tools via Homebrew
│   └── lint.sh
├── .github/
│   ├── workflows/ci.yml          # build app, swift test, lint
│   ├── workflows/release.yml     # tag → build, sign, notarize, Sparkle appcast
│   ├── ISSUE_TEMPLATE/{bug_report.yml, feature_request.yml, sensor_labels.yml}
│   ├── PULL_REQUEST_TEMPLATE.md
│   └── dependabot.yml
├── .swiftlint.yml
├── .swift-format
├── .editorconfig
├── .gitignore
├── README.md
├── CONTRIBUTING.md
├── CODE_OF_CONDUCT.md            # Contributor Covenant 2.1
├── SECURITY.md
├── CHANGELOG.md                  # Keep a Changelog format
└── LICENSE                       # MIT
```

## 7. Coding standards
- **Style:** Apple's `swift-format` (config committed) for formatting; SwiftLint for a small rule set (no force-unwrap/force-try outside tests, file ≤ 400 lines, function ≤ 50 lines, cyclomatic complexity ≤ 10). CI fails on violations; contributors may run `scripts/lint.sh` locally.
- **Naming:** Swift API Design Guidelines. Types `UpperCamelCase`, everything else `lowerCamelCase`, feature modules suffixed `Feature`.
- **Immutability:** snapshots and readers are `struct`s with `let` properties; mutable state lives only in `@Observable` models on the main actor.
- **Access control:** everything `internal` by default; only what the App needs is `public`.
- **Docs:** `///` doc comments on every `public` symbol; DocC catalog for `GaugeCore` (contributor-facing API).
- **Localization:** String Catalogs (`.xcstrings`) from day one; English only in v1.
- **Accessibility:** every menu bar label and graph has an accessibility label/value.
- **Native look:** standard SwiftUI/AppKit controls, SF Symbols, system fonts, semantic colors and materials only; Settings mirrors macOS System Settings (sidebar + grouped Form). It should be indistinguishable in style from a first-party Apple utility. No custom theming.
- **Commits:** Conventional Commits (`feat:`, `fix:` …). PRs squash-merged.

## 8. Testing
- **Framework:** Swift Testing (`import Testing`) for unit tests; XCTest only for UI tests.
- **Unit (required for every PR):** pure functions (rate calculation, SMC decoding, sensor labelling, formatters, ring buffer), models driven by fake readers.
- **Integration (macOS runner, tagged `.hardware`):** real readers return plausible values (e.g. CPU % ∈ [0,100], ≥ 1 core). Sensor/fan tests skip on CI VMs that have no SMC.
- **UI smoke test:** app launches, each feature's detail view renders with fake data.
- **Coverage target:** ≥ 80% for `GaugeCore`, `SystemKit` decoding, and each feature's Reader/Model; Views excluded.
- **Performance check:** a test asserting one full sampling pass of all features completes in < 20 ms.

## 9. CI / release
- **CI (`ci.yml`, every PR):** `xcode-27` GitHub runner → `swift test` in `Packages/GaugeKit`, `xcodebuild build` of the app (unsigned), lint. Required to pass before merge.
- **Release (`release.yml`, on `v*` tag):** archive, Developer ID sign, notarize, staple, produce `.dmg` + Sparkle appcast on GitHub Releases. Homebrew cask submitted after first stable release.
- **Versioning:** SemVer; `CHANGELOG.md` updated in each PR.

## 10. Contributor experience
- README "Build in 3 steps": clone → `open App/Gauge.xcodeproj` → Run. No required tools besides Xcode.
- `ADDING_A_FEATURE.md` walks through a full feature end-to-end, using the shipped `CPUFeature` as the template (instead of the "Uptime" mini feature first planned); good-first-issue labels on GPU, Bluetooth battery, sensor labels for more models.
- Issue templates collect `hw.model` and macOS version automatically requested in bug reports.

## 11. Decided vs left to the builder

**Decided by the user:** Apple Silicon only, macOS 14+; MIT; standard-practice structure (delegated).

**Decided by the designer (user delegated the "how"):** Approach A; v1 feature list and exclusions (§2); layered module structure (§5.1); `NSStatusItem`+`NSPopover` app layer with multi-item features (§5.3); no telemetry; Sparkle with consent-based automatic checks; Swift Testing; CI on GitHub Actions.

**Left to the builder:** exact SwiftLint rule list beyond §7; graph visual styling; default enabled items (suggest CPU, Memory, Sensors); exact settings UI layout; internal file names inside feature folders.

## 12. Resolved defaults (accepted with approval)
1. **Name:** `Gauge`. Bundle id `io.github.<owner>.gauge` — `<owner>` filled in when the GitHub repo is created.
2. **Signing:** v1 releases are **unsigned** (no Apple Developer account yet). `release.yml` builds an unsigned `.dmg` + Sparkle EdDSA-signed appcast; Developer ID signing/notarization is a later, additive step. README documents the System Settings → Privacy & Security approval step.
