# Gauge Foundation (Plan 1 of 2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Create the open-source `gauge` repository with its full module structure, shared core, system-access layer (ported from `smcdump`), one complete feature (CPU) wired into a working menu bar app, CI, and contributor documentation — the template every later feature copies.

**Architecture:** Thin Xcode app target (`App/`) + one local Swift package (`Packages/GaugeKit`) with layered targets: `CPrivateHID` → `SystemKit` → `GaugeCore` → `GaugeUI` → `<Name>Feature`. The app's `FeatureRegistry` lists features; `StatusBarController` creates one `NSStatusItem` + `NSPopover` per menu bar item.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI + AppKit, SwiftPM, Swift Testing, IOKit, GitHub Actions, swift-format, SwiftLint.

**Spec:** `docs/specs/2026-12-07-menubar-monitor-design.md` (moved into the repo in Task 1).

**Out of scope (Plan 2):** Memory, Sensors, Network, Disk, Battery features; `SensorLabels.json`; Sparkle + `release.yml`; performance test; UI smoke test.

## Global Constraints

**Tool versions — verified against GitHub/Homebrew on 2026-12-07 (use these, not older remembered versions):**
- Local toolchain: Xcode 27.2, Swift 6.4.2. CI runner label: **`xcode-27`** (GitHub-hosted, GA since 2026-10-15).
- `swift-tools-version: 6.2` in `Package.swift` (lowest version that still gives every 6.x feature we use, so contributors on Xcode 26 can build; CI and maintainers use Xcode 27).
- Formatting: the **toolchain-bundled `swift format`** subcommand (swift-format 604 ships with Swift 6.4) — no separate install. Config file `.swift-format`.
- SwiftLint **0.65.1** (Homebrew). XcodeGen **2.49.0** (one-time project generation only). `actions/checkout@v7`. Contributor Covenant **2.1** (latest release). Sparkle **2.10.1** (Plan 2).
- Swift Testing ships with the toolchain (`import Testing`); no package dependency.

- Repo root: the `gauge/` repository root (all paths below are relative to it). Bundle id `io.github.OWNER.gauge` (literal `OWNER` until the GitHub repo exists).
- Apple Silicon only; deployment target **macOS 14.0**; `swift-tools-version: 6.0`; `swiftLanguageModes: [.v6]` on the package; Swift 6 mode in the app target.
- **Prefer standard, well-maintained code over hand-written code (user requirement):** use Apple frameworks first (Foundation `FormatStyle`/`Measurement` for all number, percent, temperature and byte formatting; Swift Charts for graphs; `ServiceManagement`; `os.Logger`), then Apple-maintained packages (`apple/swift-collections` **1.7.7** — e.g. `Deque`), then other actively maintained packages. Hand-write only what no maintained API provides (SMC, private HID, Mach/proc calls) and say so in a comment.
- No third-party runtime dependencies beyond Apple's `swift-collections`.
- **Native Apple look (user requirement):** the app must look and behave like an official Apple app. Use only standard SwiftUI/AppKit controls (`Toggle`, `Picker`, `Form` with `.formStyle(.grouped)`, `NavigationSplitView`, `Settings` scene, `NSStatusItem`/`NSPopover`), SF Symbols for every icon, system fonts and text styles, semantic system colors (`.primary`, `.secondary`, `.tint`, `Color(nsColor: .controlAccentColor)`) and system materials — no custom colors, gradients, hand-drawn controls or bespoke chrome. Settings follows the macOS System Settings pattern (sidebar list with SF Symbol rows → grouped `Form` detail). Light/Dark mode, accent color, increased contrast, reduce motion and Dynamic Type-equivalent sizes come from the system automatically. Follow Apple's Human Interface Guidelines for menu bar extras and settings windows.
- Dependency rule: feature modules never import each other; `GaugeCore` and `SystemKit` never import SwiftUI/AppKit; only `SystemKit` imports `IOKit`/`CPrivateHID`.
- No network access anywhere in this plan.
- No force-unwrap / force-try outside tests. Files ≤ 400 lines, functions ≤ 50 lines.
- Everything `internal` unless the next layer up needs it; every `public` symbol has a `///` doc comment.
- Tests use Swift Testing (`import Testing`). Tests that need real hardware are tagged `.hardware` (defined in each test target as `extension Tag { @Tag static var hardware: Self }`).
- Conventional Commits. License MIT, copyright holder "Gauge contributors".
- Never copy code, assets, names, or data from closed-source apps.

## Review Focus

1. **CPU tick counters wrap** (`natural_t` = `UInt32`, wraps after long uptimes) — load must use wrapping subtraction, never go negative or crash. → Task 8 test `wrappedCountersProduceValidLoad`.
2. **Two identical snapshots / zero elapsed ticks** (sampler fires twice quickly, or after wake) — load is 0, never NaN. → Task 8 test `zeroElapsedTicksIsZeroLoad`.
3. **Reader failure** (API returns error, SMC missing on a VM/CI) — model keeps last good value, status becomes `.stale` then `.unavailable`; app does not crash; SMC connection init throws instead of trapping. → Task 8 test `readerFailureMarksStaleThenUnavailable`; Task 4 test `missingServiceThrows`.
4. **Processes appearing/exiting between samples** (pid without a previous sample, pid reuse) — excluded from top list, never negative CPU. → Task 8 test `newAndExitedProcessesAreIgnored`.
5. **Malformed SMC data** (unknown type, byte count shorter than declared size) — decoder returns `nil`, never reads out of bounds. → Task 3 tests `unknownTypeIsNil`, `shortBufferIsNil`.

---

## File map

```
gauge/
├── App/Gauge.xcodeproj                         T9
├── App/Gauge/{GaugeApp.swift, AppDelegate.swift, StatusBarController.swift,
│             FeatureRegistry.swift, SettingsView.swift, Info.plist,
│             Gauge.entitlements, Assets.xcassets, Localizable.xcstrings}   T9
├── Packages/GaugeKit/Package.swift             T1 (grown in T2–T8)
│   Sources/CPrivateHID/{include/CPrivateHID.h, shim.c}            T4
│   Sources/SystemKit/SMC/{SMCKey.swift, SMCValueDecoder.swift}    T3
│   Sources/SystemKit/SMC/{SMCConnection.swift, SMCParam.swift}    T4
│   Sources/SystemKit/HID/HIDSensors.swift                         T4
│   Sources/SystemKit/Mach/{HostCPU.swift, Processes.swift}        T5
│   Sources/SystemKit/SystemKitError.swift                         T3
│   Sources/GaugeCore/{FeatureID.swift, RingBuffer.swift, Formatters.swift,
│                      SampleStatus.swift, PrivilegedOperations.swift}  T2
│   Sources/GaugeCore/{Sampler.swift, SettingsStore.swift}         T6
│   Sources/GaugeUI/{Feature.swift, MenuBarItem.swift, Sparkline.swift}  T7
│   Sources/CPUFeature/{Reader/, Model/, Views/, CPUFeature.swift} T8
│   Sources/sensor-probe/main.swift                                T4
│   Tests/{SystemKitTests, GaugeCoreTests, GaugeUITests, CPUFeatureTests}/
├── scripts/{bootstrap.sh, lint.sh}, .swift-format, .swiftlint.yml, .github/workflows/ci.yml   T10
└── README.md, CONTRIBUTING.md, CODE_OF_CONDUCT.md, SECURITY.md, CHANGELOG.md, LICENSE,
    docs/{ARCHITECTURE.md, ADDING_A_FEATURE.md, PRIVATE_APIS.md}, .github/{ISSUE_TEMPLATE/, PULL_REQUEST_TEMPLATE.md, dependabot.yml}   T1 + T11
```

---

### Task 1: Repository bootstrap

**Files:**
- Create: `gauge/.gitignore` (Xcode + SwiftPM: `.build/`, `DerivedData/`, `*.xcuserstate`, `xcuserdata/`, `.swiftpm/`, `.DS_Store`), `gauge/.editorconfig` (4-space Swift, LF, final newline), `gauge/LICENSE` (MIT, "Copyright (c) 2026 Gauge contributors"), `gauge/README.md` (one-paragraph stub; expanded in T11)
- Create: `gauge/Packages/GaugeKit/Package.swift`, `Sources/GaugeCore/GaugeCore.swift` (empty `public enum GaugeCore { public static let version = "0.1.0" }`), `Tests/GaugeCoreTests/VersionTests.swift`
- Move: the design spec (drafted outside the repo) → `gauge/docs/specs/`, this plan → `gauge/docs/plans/`

**Interfaces:**
- Produces: `Package.swift` with `platforms: [.macOS(.v14)]`, `swiftLanguageModes: [.v6]`, library products added per target in later tasks.

- [ ] **Step 1:** `mkdir -p gauge && cd gauge && git init -b main`
- [ ] **Step 2:** Write test `VersionTests.versionIsSemver` — `#expect(GaugeCore.version.split(separator: ".").count == 3)`.
- [ ] **Step 3:** Run `swift test --package-path Packages/GaugeKit` → FAIL (no target).
- [ ] **Step 4:** Write `Package.swift` with target `GaugeCore` + test target `GaugeCoreTests`; write `GaugeCore.swift`.
- [ ] **Step 5:** Run `swift test --package-path Packages/GaugeKit` → PASS.
- [ ] **Step 6:** Create root files and move docs as listed.
- [ ] **Step 7:** `git add -A && git commit -m "chore: bootstrap repository and GaugeKit package"`

### Task 2: GaugeCore primitives

**Files:**
- Create: `Sources/GaugeCore/{FeatureID.swift, RingBuffer.swift, Formatters.swift, SampleStatus.swift, PrivilegedOperations.swift}`
- Test: `Tests/GaugeCoreTests/{RingBufferTests.swift, FormattersTests.swift}`

**Interfaces:**
- Produces:
  - `public struct FeatureID: Hashable, Sendable, RawRepresentable, ExpressibleByStringLiteral { public let rawValue: String }`
  - `public struct RingBuffer<Element: Sendable>: Sendable { public init(capacity: Int); public mutating func append(_ e: Element); public var elements: [Element] { get } /* oldest→newest */; public var last: Element? { get }; public var count: Int { get }; public let capacity: Int }` — `capacity` < 1 is clamped to 1.
  - `public enum TemperatureUnit: String, Sendable, CaseIterable { case celsius, fahrenheit }`
  - `public enum Formatters { public static func percent(_ fraction: Double) -> String; public static func temperature(celsius: Double, unit: TemperatureUnit) -> String; public static func bytesPerSecond(_ value: Double) -> String }`
  - `public enum SampleStatus: Sendable, Equatable { case ok, stale, unavailable }`
  - `public protocol PrivilegedOperations: Sendable { var isAvailable: Bool { get } }` and `public struct NoPrivilegedOperations: PrivilegedOperations` (`isAvailable == false`).

- [ ] **Step 1: Write failing tests**
```swift
@Test func ringBufferDropsOldest() {
    var b = RingBuffer<Int>(capacity: 3); [1,2,3,4].forEach { b.append($0) }
    #expect(b.elements == [2,3,4]); #expect(b.last == 4); #expect(b.count == 3)
}
@Test func ringBufferClampsCapacity() { #expect(RingBuffer<Int>(capacity: 0).capacity == 1) }
@Test(arguments: [(0.0,"0%"),(0.424,"42%"),(0.995,"100%"),(1.7,"100%"),(-0.2,"0%"),(.nan,"—")])
func percent(_ v: Double, _ s: String) { #expect(Formatters.percent(v) == s) }
@Test func temperature() {
    #expect(Formatters.temperature(celsius: 49.6, unit: .celsius) == "50°")
    #expect(Formatters.temperature(celsius: 100, unit: .fahrenheit) == "212°")
}
@Test(arguments: [(0.0,"0 B/s"),(512.0,"512 B/s"),(18_400.0,"18 KB/s"),(2_500_000.0,"2.5 MB/s")])
func rate(_ v: Double, _ s: String) { #expect(Formatters.bytesPerSecond(v) == s) }
```
- [ ] **Step 2:** `swift test --package-path Packages/GaugeKit` → FAIL (symbols missing).
- [ ] **Step 3:** Implement the types above. `percent` clamps to 0…1, rounds half-up, `NaN`→`"—"`. `bytesPerSecond` uses base-1000 units B/KB/MB/GB; < 10 of a unit shows one decimal (`2.5 MB/s`), otherwise integer.
- [ ] **Step 4:** Run tests → PASS.
- [ ] **Step 5:** `git commit -am "feat(core): add ring buffer, formatters and core value types"` (add new files first).

### Task 3: SystemKit — SMC key and value decoding

**Files:**
- Create: `Sources/SystemKit/SystemKitError.swift`, `Sources/SystemKit/SMC/SMCKey.swift`, `Sources/SystemKit/SMC/SMCValueDecoder.swift`
- Modify: `Package.swift` (add `SystemKit` library target + `SystemKitTests`)
- Test: `Tests/SystemKitTests/SMCValueDecoderTests.swift`
- Reference: port logic from the `smcdump` prototype (`smcdump/src/decode.c`) and its tests in `smcdump/tests/test_decode.c`; the prototype is not part of this repository.

**Interfaces:**
- Produces:
  - `public enum SystemKitError: Error, Equatable, Sendable { case serviceNotFound(String); case kernel(operation: String, code: Int32); case keyNotFound(String) }`
  - `public struct SMCKey: Hashable, Sendable, CustomStringConvertible { public let rawValue: UInt32; public init(rawValue: UInt32); public init?(_ string: String) /* exactly 4 ASCII chars */ ; public var description: String }`
  - `public enum SMCValueDecoder { public static func decode(type: SMCKey, bytes: [UInt8], size: Int) -> Double? }`

- [ ] **Step 1: Write failing tests** — port every case from `test_decode.c` as `@Test`s with identical values (`TC0P` round-trip, `#KEY` = `0x234b4559`, `flt ` 42.5, `sp78` 45.5 and -1.0, `fpe2` 2000, `ui16` 258, `ui32` 1280, `si8 ` -2, `si16` -100, `flag` 1, `ioft` 3.5, `ch8*` → nil, `SMCKey("abc") == nil`, `SMCKey("TOO_LONG") == nil`), plus:
```swift
@Test func unknownTypeIsNil() { #expect(SMCValueDecoder.decode(type: SMCKey("zzzz")!, bytes: [1,2], size: 2) == nil) }
@Test func shortBufferIsNil() { #expect(SMCValueDecoder.decode(type: SMCKey("flt ")!, bytes: [0,0], size: 4) == nil) }
```
- [ ] **Step 2:** `swift test --package-path Packages/GaugeKit --filter SystemKitTests` → FAIL.
- [ ] **Step 3:** Implement. Return `nil` whenever `bytes.count < size` or size mismatches the type. Same type rules as `decode.c`: `flt ` native LE Float32; `ioft` LE UInt64 / 65536; `flag` 1 byte; `ui*`/`si*` big-endian 1–4 bytes; `spXY` signed BE 2 bytes / 2^Y (Y hex digit); `fpXY` unsigned BE 2 bytes / 2^Y.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** `git commit -m "feat(systemkit): port SMC key and value decoding from prototype"`

### Task 4: SystemKit — SMC connection, HID sensors, `sensor-probe` CLI

**Files:**
- Create: `Sources/CPrivateHID/include/CPrivateHID.h` (declarations of `IOHIDEventSystemClientCreate`, `IOHIDEventSystemClientSetMatching`, `IOHIDEventSystemClientCopyServices`, `IOHIDServiceClientCopyProperty`, `IOHIDServiceClientCopyEvent`, `IOHIDEventGetFloatValue` and opaque ref typedefs — copy from `smcdump/src/hid.c`), `Sources/CPrivateHID/shim.c` (empty, `#include "CPrivateHID.h"`)
- Create: `Sources/SystemKit/SMC/SMCParam.swift` (80-byte struct mirroring `smc_param_t` in `smcdump/src/smc.c`), `Sources/SystemKit/SMC/SMCConnection.swift`, `Sources/SystemKit/HID/HIDSensors.swift`, `Sources/sensor-probe/main.swift`
- Modify: `Package.swift` (C target `CPrivateHID` with `linkerSettings: [.linkedFramework("IOKit")]`; `SystemKit` depends on it; executable `sensor-probe` depends on `SystemKit`)
- Test: `Tests/SystemKitTests/SMCConnectionTests.swift`, `Tests/SystemKitTests/HIDSensorsTests.swift`

**Interfaces:**
- Consumes: `SMCKey`, `SMCValueDecoder`, `SystemKitError` (Task 3).
- Produces:
  - `public struct SMCValue: Sendable { public let key: SMCKey; public let type: SMCKey; public let bytes: [UInt8]; public var number: Double? { get } }`
  - `public final class SMCConnection: Sendable { public init(serviceName: String = "AppleSMC") throws; public func keyCount() throws -> Int; public func key(at index: Int) throws -> SMCKey; public func read(_ key: SMCKey) throws -> SMCValue; public func allKeys() throws -> [SMCKey] }` — `IOServiceClose` in `deinit`; all calls serialized with an `NSLock` stored as `let`.
  - `public struct HIDTemperatureSensor: Sendable, Equatable { public let name: String; public let celsius: Double }`, `public enum HIDSensors { public static func temperatures() -> [HIDTemperatureSensor] }` — returns `[]` (never traps) if the client cannot be created; drops sensors whose event is nil.

- [ ] **Step 1: Write failing tests**
```swift
@Test func missingServiceThrows() {
    #expect(throws: SystemKitError.serviceNotFound("NoSuchService")) { try SMCConnection(serviceName: "NoSuchService") }
}
@Test(.tags(.hardware)) func readsKeyCount() throws { #expect(try SMCConnection().keyCount() > 100) }
@Test(.tags(.hardware)) func keyCountMatchesHashKEY() throws {
    let smc = try SMCConnection(); #expect(try smc.read(SMCKey("#KEY")!).number == Double(try smc.keyCount()))
}
@Test(.tags(.hardware)) func hidTemperaturesArePlausible() {
    let t = HIDSensors.temperatures(); #expect(!t.isEmpty); #expect(t.allSatisfy { (-20...150).contains($0.celsius) })
}
```
- [ ] **Step 2:** `swift test --package-path Packages/GaugeKit --filter SystemKitTests` → FAIL.
- [ ] **Step 3:** Implement following `smcdump/src/smc.c` (selector 2; commands 5 read, 8 key-at-index, 9 key-info; `#KEY` count big-endian) and `smcdump/src/hid.c` (matching `PrimaryUsagePage 0xff00`, `PrimaryUsage 5`, event type 15, field `15 << 16`, name from `"Product"`). Add `#if !arch(arm64) #error("Gauge supports Apple Silicon only") #endif` in `SMCConnection.swift`.
- [ ] **Step 4:** Run → PASS on the Mac (`.hardware` tests included).
- [ ] **Step 5:** Implement `sensor-probe` with the same flags as `smcdump` (`-p PREFIX`, `-k KEY`, `-c`, `-t`, `-w SECONDS`) using `SMCConnection`/`HIDSensors`. Verify: `swift run --package-path Packages/GaugeKit sensor-probe -k F0Ac` prints one line starting `F0Ac  [flt ]`.
- [ ] **Step 6:** `git commit -m "feat(systemkit): add SMC connection, HID temperature sensors and sensor-probe CLI"`

### Task 5: SystemKit — host CPU ticks and process CPU times

**Files:**
- Create: `Sources/SystemKit/Mach/HostCPU.swift`, `Sources/SystemKit/Mach/Processes.swift`
- Test: `Tests/SystemKitTests/HostCPUTests.swift`

**Interfaces:**
- Produces:
  - `public struct CPUTicks: Sendable, Equatable { public var user, system, idle, nice: UInt32; public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) }`
  - `public enum HostCPU { public static func perCoreTicks() throws -> [CPUTicks] }` — via `host_processor_info(PROCESSOR_CPU_LOAD_INFO)`; must `vm_deallocate` the returned array.
  - `public struct ProcessCPUTime: Sendable, Equatable { public let pid: Int32; public let name: String; public let cpuTimeNanos: UInt64 }`
  - `public enum Processes { public static func cpuTimes() -> [ProcessCPUTime] }` — `proc_listallpids` + `proc_pid_rusage(RUSAGE_INFO_V4)` (`ri_user_time + ri_system_time`, converted with `mach_timebase_info`) + `proc_name`; silently skips pids that fail (no permission / exited).

- [ ] **Step 1: Write failing tests**
```swift
@Test(.tags(.hardware)) func coreCountMatchesSystem() throws {
    #expect(try HostCPU.perCoreTicks().count == ProcessInfo.processInfo.processorCount)
}
@Test(.tags(.hardware)) func seesOwnProcess() {
    #expect(Processes.cpuTimes().contains { $0.pid == ProcessInfo.processInfo.processIdentifier })
}
```
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement as specified.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** `git commit -m "feat(systemkit): add per-core CPU ticks and process CPU times"`

### Task 6: GaugeCore — Sampler and SettingsStore

**Files:**
- Create: `Sources/GaugeCore/Sampler.swift`, `Sources/GaugeCore/SettingsStore.swift`
- Test: `Tests/GaugeCoreTests/SamplerTests.swift`, `Tests/GaugeCoreTests/SettingsStoreTests.swift`

**Interfaces:**
- Consumes: `FeatureID`, `TemperatureUnit` (Task 2).
- Produces:
  - `@MainActor public final class Sampler { public init(interval: Duration = .seconds(2)); public var interval: Duration { get set } /* restarts the loop */; public func subscribe(_ handler: @escaping @MainActor () async -> Void) -> SamplerSubscription; public func start(); public func stop(); public var isRunning: Bool { get } }`
  - `@MainActor public final class SamplerSubscription { public func cancel() }` — also cancels on deinit.
  - `@MainActor public final class SettingsStore { public init(defaults: UserDefaults = .standard); public func isEnabled(itemID: String, default: Bool) -> Bool; public func setEnabled(_ on: Bool, itemID: String); public var interval: Duration { get set } /* allowed: 1, 2, 5 s; anything else reads back as 2 s */; public var temperatureUnit: TemperatureUnit { get set } }` — keys `item.<id>.enabled`, `sampling.intervalSeconds`, `display.temperatureUnit`.
  - Sampler fires all handlers once immediately on `start()`, then every `interval` using `Task.sleep(for:)`.

- [ ] **Step 1: Write failing tests**
```swift
@MainActor @Test func firesImmediatelyAndRepeatedly() async throws {
    let s = Sampler(interval: .milliseconds(50)); var n = 0
    let sub = s.subscribe { n += 1 }; s.start()
    try await Task.sleep(for: .milliseconds(180)); s.stop()
    #expect(n >= 3); _ = sub
}
@MainActor @Test func cancelledSubscriptionStopsReceiving() async throws {
    let s = Sampler(interval: .milliseconds(20)); var n = 0
    let sub = s.subscribe { n += 1 }; s.start(); sub.cancel(); let snapshot = n
    try await Task.sleep(for: .milliseconds(80)); s.stop(); #expect(n == snapshot)
}
@MainActor @Test func settingsDefaultsAndValidation() {
    let d = UserDefaults(suiteName: "test.\(UUID())")!; let s = SettingsStore(defaults: d)
    #expect(s.isEnabled(itemID: "cpu", default: true)); s.setEnabled(false, itemID: "cpu")
    #expect(!s.isEnabled(itemID: "cpu", default: true))
    #expect(s.interval == .seconds(2)); d.set(7, forKey: "sampling.intervalSeconds"); #expect(s.interval == .seconds(2))
    s.interval = .seconds(5); #expect(s.interval == .seconds(5)); #expect(s.temperatureUnit == .celsius)
}
```
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement as specified (one `Task` loop owned by the sampler; handlers stored in a dictionary keyed by `ObjectIdentifier` of the subscription).
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** `git commit -m "feat(core): add shared sampler and settings store"`

### Task 7: GaugeUI — Feature protocol, MenuBarItem, Sparkline

**Files:**
- Create: `Sources/GaugeUI/Feature.swift`, `Sources/GaugeUI/MenuBarItem.swift`, `Sources/GaugeUI/Sparkline.swift`
- Modify: `Package.swift` (`GaugeUI` depends on `GaugeCore`)
- Test: `Tests/GaugeUITests/SparklineTests.swift`

**Interfaces:**
- Consumes: `FeatureID`, `Sampler`, `SettingsStore`.
- Produces (spec §5.2, with `AnyView` instead of associated types so the app can iterate `[any Feature]`):
```swift
@MainActor public protocol Feature: AnyObject {
    static var id: FeatureID { get }
    static var displayName: LocalizedStringResource { get }
    var isAvailable: Bool { get }
    var menuBarItems: [MenuBarItem] { get }
    var detailView: AnyView { get }
    var settingsView: AnyView? { get }
    func start(sampler: Sampler)
    func stop()
    func detailDidOpen()
    func detailDidClose()
}
public struct MenuBarItem: Identifiable { public let id: String; public let title: LocalizedStringResource; public let defaultEnabled: Bool; public let label: @MainActor () -> AnyView }
public struct Sparkline: View { public init(values: [Double], range: ClosedRange<Double>) }
```
  - `Sparkline` exposes `static func points(values: [Double], range: ClosedRange<Double>, in size: CGSize) -> [CGPoint]` (internal, `@testable`) — x evenly spaced, y = 0 at top; values clamped to range; empty input → `[]`; single value → one point at the right edge.

- [ ] **Step 1: Write failing tests**
```swift
@Test func pointsSpanWidthAndInvertY() {
    let p = Sparkline.points(values: [0, 1], range: 0...1, in: CGSize(width: 10, height: 4))
    #expect(p == [CGPoint(x: 0, y: 4), CGPoint(x: 10, y: 0)])
}
@Test func pointsClampAndHandleEdges() {
    #expect(Sparkline.points(values: [], range: 0...1, in: .init(width: 10, height: 4)).isEmpty)
    #expect(Sparkline.points(values: [5], range: 0...1, in: .init(width: 10, height: 4)) == [CGPoint(x: 10, y: 0)])
}
```
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement; `Sparkline.body` draws a `Path` through `points` with `.stroke(.tint, lineWidth: 1.5)` and an accessibility label of the last value.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** `git commit -m "feat(ui): add Feature protocol, menu bar item and sparkline"`

### Task 7b: Menu bar display styles (user-approved scope addition)

**Files:**
- Create: `Sources/GaugeCore/MenuBarStyle.swift`, `Sources/GaugeUI/MeterViews.swift`
- Modify: `Sources/GaugeCore/SettingsStore.swift`, `Sources/GaugeUI/MenuBarItem.swift`
- Test: `Tests/GaugeCoreTests/SettingsStoreTests.swift`, `Tests/GaugeUITests/MenuBarItemTests.swift`

**Interfaces:**
- Consumes: `SettingsStore` (T6), `MenuBarItem`, `Sparkline` (T7).
- Produces:
  - GaugeCore: `public enum MenuBarStyle: String, Sendable, CaseIterable, Identifiable { case value, graph, ring, bar; public var id: String { rawValue } }` — `value` = text (e.g. "42%"), `graph` = Sparkline, `ring` = circular gauge, `bar` = linear gauge.
  - GaugeCore `SettingsStore`: `public func style(itemID: String, default: MenuBarStyle) -> MenuBarStyle` / `public func setStyle(_ style: MenuBarStyle, itemID: String)` — key `item.<id>.style`; unknown/missing → default.
  - GaugeUI `MenuBarItem` gains `public let supportedStyles: [MenuBarStyle]` (non-empty; first element is the default) and its label becomes `public let label: @MainActor (MenuBarStyle) -> AnyView`; init `MenuBarItem(id:title:defaultEnabled:supportedStyles:label:)`. `public func resolvedStyle(_ stored: MenuBarStyle?) -> MenuBarStyle` returns `stored` if supported, else `supportedStyles[0]`. Init with empty `supportedStyles` falls back to `[.value]`.
  - GaugeUI `MeterViews.swift`: `public struct MeterRing: View { public init(fraction: Double) }` built on native SwiftUI `Gauge` with `.gaugeStyle(.accessoryCircularCapacity)`; `public struct MeterBar: View { public init(fraction: Double) }` with `.gaugeStyle(.accessoryLinearCapacity)`. Fractions clamped to 0…1, non-finite → 0. Sized for the menu bar (≈ 16 pt tall).

- [ ] **Step 1: Write failing tests**
```swift
@MainActor @Test func styleRoundTripsAndDefaults() throws {
    let d = try #require(UserDefaults(suiteName: "test.\(UUID())")); let s = SettingsStore(defaults: d)
    #expect(s.style(itemID: "cpu", default: .value) == .value)
    s.setStyle(.ring, itemID: "cpu"); #expect(s.style(itemID: "cpu", default: .value) == .ring)
    d.set("bogus", forKey: "item.cpu.style"); #expect(s.style(itemID: "cpu", default: .graph) == .graph)
}
@MainActor @Test func resolvedStyleFallsBackToFirstSupported() {
    let item = MenuBarItem(id: "x", title: "X", defaultEnabled: true, supportedStyles: [.value, .ring]) { _ in AnyView(EmptyView()) }
    #expect(item.resolvedStyle(.ring) == .ring); #expect(item.resolvedStyle(.graph) == .value); #expect(item.resolvedStyle(nil) == .value)
}
@MainActor @Test func emptySupportedStylesDefaultsToValue() {
    let item = MenuBarItem(id: "x", title: "X", defaultEnabled: true, supportedStyles: []) { _ in AnyView(EmptyView()) }
    #expect(item.supportedStyles == [.value])
}
```
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement as specified (native `Gauge` only — no custom drawing).
- [ ] **Step 4:** Run full suite → PASS, no warnings.
- [ ] **Step 5:** `git commit -m "feat(ui): add selectable menu bar display styles"`

### Task 8: CPUFeature — the reference feature

**Files:**
- Create: `Sources/CPUFeature/Reader/CPUReading.swift` (protocol + `SystemCPUReader`), `Sources/CPUFeature/Reader/CPULoadCalculator.swift` (pure functions), `Sources/CPUFeature/Model/CPUModel.swift`, `Sources/CPUFeature/Views/{CPUMenuBarLabel.swift, CPUDetailView.swift}`, `Sources/CPUFeature/CPUFeature.swift`
- Modify: `Package.swift` (`CPUFeature` depends on `GaugeCore`, `GaugeUI`, `SystemKit`)
- Test: `Tests/CPUFeatureTests/{CPULoadCalculatorTests.swift, CPUModelTests.swift}`

**Interfaces:**
- Consumes: `CPUTicks`, `HostCPU`, `ProcessCPUTime`, `Processes` (T5); `RingBuffer`, `SampleStatus`, `Sampler`, `Formatters` (T2, T6); `Feature`, `MenuBarItem`, `Sparkline` (T7).
- Produces:
  - `public struct CPUSnapshot: Sendable, Equatable { public let cores: [CPUTicks]; public let processes: [ProcessCPUTime]; public let timestamp: ContinuousClock.Instant }`
  - `public struct CPULoad: Sendable, Equatable { public let total: Double; public let perCore: [Double]; public let user: Double; public let system: Double }` (fractions 0…1)
  - `public struct ProcessUsage: Sendable, Equatable, Identifiable { public let pid: Int32; public let name: String; public let fraction: Double; public var id: Int32 { pid } }` (fraction of one core, 0…`coreCount`)
  - `func cpuLoad(from: [CPUTicks], to: [CPUTicks]) -> CPULoad` — wrapping `&-` per counter; uses `min(from.count, to.count)` cores; zero elapsed → 0.
  - `func topProcesses(from: [ProcessCPUTime], to: [ProcessCPUTime], elapsedNanos: UInt64, limit: Int) -> [ProcessUsage]` — only pids present in both with the same name; skips `to < from`; sorted desc; `elapsedNanos == 0` → `[]`.
  - `public protocol CPUReading: Sendable { func read(includeProcesses: Bool) throws -> CPUSnapshot }`; `public struct SystemCPUReader: CPUReading`.
  - `@MainActor @Observable public final class CPUModel { public init(reader: any CPUReading, historyCapacity: Int = 300); public private(set) var load: CPULoad?; public private(set) var history: RingBuffer<Double>; public private(set) var topProcesses: [ProcessUsage]; public private(set) var status: SampleStatus; public var includeProcesses: Bool; public func sample() async }` — first successful sample only stores the baseline (`load` stays nil); a failure after success → `.stale`; 3 consecutive failures or failure before any success → `.unavailable`; success → `.ok`. Reads run via `Task.detached` off the main actor.
  - `public final class CPUMonitor: Feature` — `id "cpu"`, one `MenuBarItem(id: "cpu", title: "CPU", defaultEnabled: true, supportedStyles: [.value, .graph, .ring, .bar])` whose label renders per style: `.value` → `Formatters.percent`, `.graph` → `Sparkline(values: history, range: 0...1)` (~40×16 pt), `.ring` → `MeterRing`, `.bar` → `MeterBar`, each with a small `cpu` SF Symbol; `detailDidOpen/Close` toggle `model.includeProcesses`.

- [ ] **Step 1: Write failing tests** (`CPULoadCalculatorTests`)
```swift
@Test func computesLoad() {
    let a = [CPUTicks(user: 100, system: 50, idle: 850, nice: 0)]
    let b = [CPUTicks(user: 150, system: 100, idle: 950, nice: 0)]
    let l = cpuLoad(from: a, to: b)
    #expect(l.total == 0.5); #expect(l.user == 0.25); #expect(l.system == 0.25); #expect(l.perCore == [0.5])
}
@Test func wrappedCountersProduceValidLoad() {
    let a = [CPUTicks(user: .max - 9, system: 0, idle: 0, nice: 0)]
    let b = [CPUTicks(user: 10, system: 0, idle: 20, nice: 0)]
    #expect(cpuLoad(from: a, to: b).total == 0.5)  // 20 user, 20 idle
}
@Test func zeroElapsedTicksIsZeroLoad() {
    let a = [CPUTicks(user: 5, system: 5, idle: 5, nice: 0)]
    let l = cpuLoad(from: a, to: a); #expect(l.total == 0); #expect(!l.total.isNaN)
}
@Test func mismatchedCoreCountsUseCommonCores() {
    let a = [CPUTicks(user: 0, system: 0, idle: 0, nice: 0)]
    let b = [CPUTicks(user: 10, system: 0, idle: 10, nice: 0), CPUTicks(user: 99, system: 0, idle: 0, nice: 0)]
    #expect(cpuLoad(from: a, to: b).perCore == [0.5])
}
@Test func newAndExitedProcessesAreIgnored() {
    let a = [ProcessCPUTime(pid: 1, name: "a", cpuTimeNanos: 0), ProcessCPUTime(pid: 2, name: "b", cpuTimeNanos: 0),
             ProcessCPUTime(pid: 4, name: "old", cpuTimeNanos: 500)]
    let b = [ProcessCPUTime(pid: 1, name: "a", cpuTimeNanos: 1_000), ProcessCPUTime(pid: 3, name: "new", cpuTimeNanos: 9_000),
             ProcessCPUTime(pid: 4, name: "reused", cpuTimeNanos: 9_000), ProcessCPUTime(pid: 2, name: "b", cpuTimeNanos: 500)]
    let top = topProcesses(from: a, to: b, elapsedNanos: 1_000, limit: 5)
    #expect(top.map(\.pid) == [1, 2]); #expect(top[0].fraction == 1.0); #expect(top[1].fraction == 0.5)
}
```
  (`CPUModelTests`, with a `FakeCPUReader` returning a scripted `[Result<CPUSnapshot, Error>]`)
```swift
@MainActor @Test func firstSampleIsBaselineSecondProducesLoad() async { /* 2 successes → load != nil, history.count == 1, status == .ok */ }
@MainActor @Test func readerFailureMarksStaleThenUnavailable() async {
    /* success, success, fail → .stale and load unchanged; fail, fail → .unavailable */
}
@MainActor @Test func failureBeforeAnySuccessIsUnavailable() async { /* fail → .unavailable, load == nil */ }
```
- [ ] **Step 2:** `swift test --package-path Packages/GaugeKit --filter CPUFeatureTests` → FAIL.
- [ ] **Step 3:** Implement calculator and reader.
- [ ] **Step 4:** Implement `CPUModel`, views (`CPUMenuBarLabel`: "CPU" caption + `Formatters.percent`; `CPUDetailView`: total %, user/system, `Sparkline` of history 0…1, per-core bars, top 5 processes list, "—" when unavailable, accessibility labels), and `CPUFeature`.
- [ ] **Step 5:** Run → PASS. Also run full `swift test --package-path Packages/GaugeKit` → all PASS.
- [ ] **Step 6:** `git commit -m "feat(cpu): add CPU feature with load calculation, model and views"`

### Task 9: App shell

**Files:**
- Create: `App/Gauge/GaugeApp.swift` (`@main`, `@NSApplicationDelegateAdaptor(AppDelegate.self)`, a `Settings { SettingsView() }` scene), `AppDelegate.swift`, `StatusBarController.swift`, `FeatureRegistry.swift`, `SettingsView.swift`, `Info.plist` (`LSUIElement = true`, `LSMinimumSystemVersion = 14.0`), `Gauge.entitlements` (sandbox **off**, hardened runtime on), `Assets.xcassets` (AppIcon placeholder), `Localizable.xcstrings`
- Create: `App/Gauge.xcodeproj` — target `Gauge`, a **folder-synchronized group** for `App/Gauge/`, local package reference `../Packages/GaugeKit` with products `GaugeCore`, `GaugeUI`, `CPUFeature`; scheme `Gauge` shared. Generate once with XcodeGen (`brew install xcodegen`; temporary `project.yml` with `type: syncedFolder`, then delete `project.yml` — it is **not** committed) or create in Xcode; either way contributors only need Xcode.

**Interfaces:**
- Consumes: `Feature`, `MenuBarItem` (T7); `Sampler`, `SettingsStore` (T6); `CPUMonitor` in module `CPUFeature` (T8).
- Produces:
  - `@MainActor enum FeatureRegistry { static func makeAll() -> [any Feature] }` — returns `[CPUMonitor()]`; this is the one line later features add to.
  - `@MainActor final class StatusBarController { init(features: [any Feature], settings: SettingsStore, sampler: Sampler); func reload() }` — for each available feature × enabled item: `NSStatusItem` with `autosaveName = "gauge.<itemID>"`, button hosts `NSHostingView(rootView: item.label())`, click toggles an `NSPopover` (`.transient`) with `NSHostingController(rootView: feature.detailView)`; calls `detailDidOpen/Close` via `NSPopoverDelegate`.
  - `SettingsView` — macOS System Settings pattern: `NavigationSplitView` sidebar with a "General" row (SF Symbol `gearshape`) plus one row per feature (feature's SF Symbol + name + trailing `Toggle` bound to its items' enabled state); detail pane is a `Form` with `.formStyle(.grouped)`:
    - General: update interval `Picker` (1/2/5 s), temperature unit `Picker`, "Launch at login" `Toggle` via `SMAppService.mainApp.register()/unregister()` with the error shown inline on failure.
    - Feature: a "Menu Bar" section with, per `MenuBarItem`, a `Toggle` (shown) and a `Picker` of its `supportedStyles` (labels "Value", "Graph", "Ring", "Bar"), then the feature's own `settingsView` if non-nil. Changes call `settings.setEnabled/setStyle` then `controller.reload()`.
    - Standard controls, SF Symbols and system colors only (Global Constraints → Native Apple look). Window min size ≈ 680×460.
  - `Feature` gains `static var symbolName: String { get }` (SF Symbol for the sidebar; CPU uses `"cpu"`) — add it to the protocol in this task with a doc comment.
  - `StatusBarController` renders each item with `item.label(item.resolvedStyle(settings stored style))`.

- [ ] **Step 1:** Create the files and project as specified.
- [ ] **Step 2:** Build: `xcodebuild -project App/Gauge.xcodeproj -scheme Gauge -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO build` → `** BUILD SUCCEEDED **`.
- [ ] **Step 3:** Run the built app; verify manually: one CPU item appears; switching its style in Settings among Value/Graph/Ring/Bar updates the menu bar immediately; Settings looks like System Settings in both Light and Dark mode; in the menu bar and updates every 2 s; clicking opens the popover with graph, per-core bars and top processes; disabling CPU in Settings removes the item; `ps -o %cpu -p $(pgrep -x Gauge)` averages < 1%.
- [ ] **Step 4:** `git add App && git commit -m "feat(app): add menu bar app shell with feature registry and settings"`

### Task 10: Tooling and CI

**Files:**
- Create: `.swift-format` (indent 4, line length 120, `"respectsExistingLineBreaks": true`), `.swiftlint.yml` (opt-in `force_unwrapping`; `force_try` error; `file_length` warn 400; `function_body_length` warn 50; `cyclomatic_complexity` warn 10; `excluded: [.build, Packages/GaugeKit/.build]`; disable force rules for `Tests/` via a nested `.swiftlint.yml` in `Packages/GaugeKit/Tests`), `scripts/bootstrap.sh` (`brew install swiftlint`; formatting uses toolchain `swift format`), `scripts/lint.sh` (`swift format lint --strict -r App Packages/GaugeKit/Sources Packages/GaugeKit/Tests && swiftlint --strict`), `.github/workflows/ci.yml`, `.github/dependabot.yml` (github-actions weekly)

**Interfaces:**
- `ci.yml`: on `pull_request` and `push` to `main`; `runs-on: xcode-27`; jobs `test` (`GAUGE_SKIP_HARDWARE=1 swift test --package-path Packages/GaugeKit` — CI VMs have no SMC, so every `.hardware` test carries `.enabled(if: !skipHardware)`), `build` (the Task 9 `xcodebuild` command), `lint` (`brew install swiftlint && scripts/lint.sh`); all jobs use `actions/checkout@v7`.

- [ ] **Step 1:** Add `.enabled(if: !skipHardware)` trait to every `.hardware` test (shared `let skipHardware = ProcessInfo.processInfo.environment["GAUGE_SKIP_HARDWARE"] != nil` per test target). Verify: `GAUGE_SKIP_HARDWARE=1 swift test --package-path Packages/GaugeKit` → PASS with hardware tests reported as skipped.
- [ ] **Step 2:** Add config files and scripts; `chmod +x scripts/*.sh`.
- [ ] **Step 3:** `scripts/bootstrap.sh && scripts/lint.sh` → exit 0 (fix any violations in code, not by loosening rules beyond the values above).
- [ ] **Step 4:** Add `ci.yml` and `dependabot.yml`; validate YAML with `python3 -c "import yaml,sys;[yaml.safe_load(open(f)) for f in sys.argv[1:]]" .github/workflows/ci.yml .github/dependabot.yml`.
- [ ] **Step 5:** `git commit -m "ci: add lint configuration, scripts and GitHub Actions workflow"`

### Task 11: Contributor documentation

**Files:**
- Create/expand: `README.md` (what it is, screenshot placeholder, features, requirements: Apple Silicon + macOS 14, install note for unsigned builds — System Settings → Privacy & Security → Open Anyway, "Build in 3 steps", privacy statement: no telemetry, link to CONTRIBUTING), `CONTRIBUTING.md` (setup, `swift test`, `scripts/lint.sh`, Conventional Commits, branch → PR → squash-merge, CHANGELOG entry required, what makes a good first issue), `CODE_OF_CONDUCT.md` (Contributor Covenant 2.1, contact = GitHub private vulnerability reporting / maintainers), `SECURITY.md` (report via GitHub private advisories; scope incl. future privileged helper), `CHANGELOG.md` (Keep a Changelog, `## [Unreleased]` listing this plan's work)
- Create: `docs/ARCHITECTURE.md` (layer diagram and dependency rules from spec §5.1, data flow Sampler → Reader → Model → View, threading model), `docs/ADDING_A_FEATURE.md` (the three edits from spec §5.3, walking through the `CPUFeature` module (`CPUMonitor` class) file-by-file as the template, test checklist mirroring Task 8), `docs/PRIVATE_APIS.md` (IOHIDEventSystemClient: what, why, where (`CPrivateHID`, `HIDSensors`), behaviour if removed: empty list → sensors hidden; AppleSMC user client: undocumented, read-only)
- Create: `.github/ISSUE_TEMPLATE/{bug_report.yml, feature_request.yml, sensor_labels.yml}` (bug report requires `Mac model (sysctl -n hw.model)` and `macOS version` fields), `.github/PULL_REQUEST_TEMPLATE.md` (checklist: tests added, `swift test` passes, lint passes, CHANGELOG updated, no new private API without PRIVATE_APIS.md entry)

- [ ] **Step 1:** Write the files.
- [ ] **Step 2:** Verify every relative link resolves: `grep -oE '\]\(([^)#]+)' -r *.md docs .github | …` — each target path exists.
- [ ] **Step 3:** Verify the README "Build in 3 steps" from a fresh clone: `git clone <path to your gauge clone> $TMPDIR/gauge-check && xcodebuild -project $TMPDIR/gauge-check/App/Gauge.xcodeproj -scheme Gauge CODE_SIGNING_ALLOWED=NO build` → succeeds.
- [ ] **Step 4:** `git commit -m "docs: add contributor guides, architecture docs and GitHub templates"`
