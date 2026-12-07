# Gauge Features (Plan 2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax for tracking. **Execution is parallel** (see "Execution order"): Tasks 1–6 run at the same time after Task 0, on the single branch `feat/foundation`. There are no other branches and no worktrees.

**Goal:** Add the remaining five monitors (Memory, Sensors with its Temperature and Fans items, Network, Disk, Battery) plus Sparkle updates. Each is built on the shared GaugeUI parts, with CPU as the reference feature.

**Architecture:** Each feature is a self-contained module, `<Name>Feature`, holding a SystemKit reader, an `@MainActor @Observable` model, dropdown views, a menu bar item and settings rows. It is registered in `GaugeFeatures`. Shared additions are built once, in Task 0, before any feature starts. Updates live in `App/Gauge/Updates`.

**Tech Stack:** Swift 6, SwiftUI, Swift Charts, Swift Testing, SwiftPM, Sparkle 2.10.1, swift-collections; IOKit, Mach, sysctl, getifaddrs, SystemConfiguration, CoreWLAN, IOPowerSources; SMC and HID through the existing SystemKit.

**Specs:** `docs/specs/2026-12-07-menubar-monitor-design.md` (§2, §5.4, §5.5, §12) and `docs/specs/2026-12-07-native-ui-design.md` (§5.1–§5.3, §7). Native-ui §5.2 is each dropdown's contract.

## Global Constraints

- Apple Silicon only, macOS 14+, Swift 6 language mode, strict concurrency, and no compiler warnings.
- One branch, `feat/foundation`. No other branches, no worktrees and no push until the whole app is ready.
- No network traffic of any kind except Sparkle's update check, which runs only after consent or when the user asks. There is no public IP yet: the user will supply a solution later, so leave only a documented seam.
- Use public APIs only, except SMC and HID, which already sit behind SystemKit. SystemKit is the only module that touches IOKit, Mach, sysctl or private APIs.
- Don't copy code, assets, names or data from closed-source apps, and never decrypt any app's sensor recipes.
- Feature modules never import each other. The `GaugeFeatures` registry is the only module that imports them all.
- Every user-facing string goes in the module's String Catalog (`bundle: .module`, using CPU's `.cpuFeature`-style helper). Docs comments are required on public symbols (SwiftLint `missing_docs`).
- Testing uses Swift Testing with TDD. Hardware tests are tagged `.hardware` and are skipped by `GAUGE_SKIP_HARDWARE` and on VMs without SMC or a battery.
- Keep files under 400 lines and functions under 50. Use named constants, not magic numbers.
- **Parallel-safety rules for Tasks 1–5:**
  - A task touches only `Sources/<Feature>/`, `Tests/<Feature>Tests/` and its own `SystemKit/<Area>/` and `Tests/SystemKitTests/<Area>/` folders.
  - Build with `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-<feature>`.
  - Run no xcodebuild.
  - Commit with `git add <own paths>` only. If `index.lock` is busy, retry.
- **Task 6** touches only `App/` (Updates, plus the four App files it lists), `.github/workflows/release.yml`, `docs/RELEASING.md` and the Xcode project. It builds with `-derivedDataPath /private/tmp/gauge-updates-dd`.

## Review Focus

1. **No-hardware Macs and VMs.** Desktops have no battery, VMs have no SMC sensors or fans, and some machines have no Wi-Fi. The item is unavailable and not offered by default, and there's no crash and no endless spinner (Battery 5, Sensors 2, Network 3).
2. **Counters that wrap or reset.** This covers 32-bit `if_data` wrap, interfaces going away mid-sample, disks ejected between samples, and sleep and wake. Rates never go negative and never spike (Network 3, Disk 4).
3. **Unit and locale changes while running.** Switching °C/°F updates the menu bar, the dropdown and the threshold label without a relaunch. Byte units follow the locale (Sensors 2, Memory 1, Disk 4).
4. **Popover open/close sampling cost.** Expensive work (process memory, all-sensor reads, per-volume stats) runs only while the dropdown is open, following CPU's `includeProcesses` pattern (all features).
5. **Update consent.** No update request is made before the user agrees, or before they press Check Now or choose "Check for Updates…" (Task 6).

## Rulings on the drafts' open questions (decided by the controller; the user can overrule)

- **Memory:** "used" = App + Wired + Compressed, as in Activity Monitor. The pressure graph plots (Wired + Compressed) ÷ physical, with the whole series coloured by the current level and the level word shown in the qualifier.
- **Sensors:** a model's label entry is authoritative, and the generic "Other" fallback applies only to models without an entry. v1 ships only the verified keys, and GPU/Memory rows follow as a JSON-only contribution. The Fans warning threshold is a fraction of the min–max range, 0.5–1, default 90%.
- **Network:**
  - Never prompt for Location by default. A "Show Wi-Fi network name" setting, off by default, is the only path that asks.
  - Use getifaddrs with wrap handling. A move to `if_data64` is a later change confined to SystemKit.
  - "This Session" means since launch, counted while sampling, and not persisted.
  - Network shows stacked ↓/↑ in both value styles, through `MenuBarPair`.
  - Only hardware Wi-Fi and Ethernet ports count; VPN tunnels and bridges are excluded.
- **Disk:** tags are "External", "Disk Image" and "Network". Drives whose location is "File" are excluded from the read/write totals.
- **Battery:**
  - No warning while on AC power.
  - The temperature comes from the registry, then SMC `TB0T`, otherwise it is shown as unavailable.
  - Maximum Capacity = NominalChargeCapacity ÷ DesignCapacity, as in System Settings.
- **Updates:**
  - Task 6 owns its four App edits.
  - Keep the hardened runtime. If Sparkle fails to load, add `disable-library-validation` until Developer ID signing exists, and document it.
  - `CFBundleVersion` comes from `github.run_number`, and RELEASING.md documents "never rename release.yml".
  - The Temperature-unit row in General is added in Task 0, so Task 6's later edits to General don't conflict with it.

---

## Execution order

1. **Task 0: shared additions.** One implementer runs this alone and it is reviewed before anything else starts.
2. **Tasks 1–6 in parallel:** one implementer per task, each reviewed independently with the usual fix loop.
3. **Task 7: integration.** One implementer runs this after all of 1–6 are complete.
4. **Final whole-branch review and one fix wave.**

---

### Task 0: Shared additions and module scaffolding

**Files:**
- Modify: `Packages/GaugeKit/Package.swift`
- Modify: `Packages/GaugeKit/Sources/GaugeFeatures/FeatureRegistry.swift`
- Create placeholders: `Sources/{Memory,Sensors,Network,Disk,Battery}Feature/` each with `Resources/Localizable.xcstrings` (an empty catalog) and one stub `.swift` file, plus `Tests/<Feature>Tests/` with one placeholder test each. The stubs declare `public final class <Name>Monitor: Feature` with an empty `menuBarItems`, so the registry compiles and the app stays shippable.
- GaugeCore: `WarningRule.swift`, `Formatters.swift`, `SettingsStore.swift`, plus their tests
- GaugeUI: `MenuBar/MenuBarItem.swift`, `MenuBar/MenuBarReading.swift`, `MenuBar/MenuBarLabel.swift`, `Dropdown/ValueRow.swift` (new), `Dropdown/DropdownMenuItem.swift`, plus their tests
- SystemKit: `Mach/Processes.swift` (visibility only), with `linkerSettings` in Package.swift
- App: `ItemSettingsPane.swift`, `SettingsModel.swift`, `GeneralSettingsPane.swift`, `Localizable.xcstrings`, `Info.plist`

**Interfaces (Produces; Tasks 1–6 consume these exact names):**
- **Package.swift:** targets and test targets for MemoryFeature, SensorsFeature, NetworkFeature, DiskFeature and BatteryFeature, exactly as listed in each task's "Task 0 needs" below.
  - SensorsFeature also gets `.copy("Resources/SensorLabels.json")`.
  - NetworkFeature gets `linkerSettings: [.linkedFramework("CoreLocation")]`.
  - SystemKit gets `linkerSettings: [.linkedFramework("SystemConfiguration"), .linkedFramework("CoreWLAN")]`.
  - All five are added to `GaugeFeatures`' dependencies.
  - Task 0 creates an empty placeholder `SensorLabels.json` (`{}`).
- **Registry:** `makeAll()` order is CPU, Memory, Sensors, Network, Disk, Battery.
- **GaugeCore:**
  - `WarningRule.onOff(defaultEnabled:)` and `WarningRule.hasAdjustableThreshold`.
  - `Formatters.bytes(_:style:locale:)`, with style `.file` by default; negative input is treated as 0.
  - `SettingsStore.currentTemperatureUnit(in:)` (nonisolated static).
- **GaugeUI:**
  - `MenuBarItem.warningSwitchTitle: LocalizedStringResource?`.
  - `MenuBarPair` (with `Half`) and `MenuBarReading.pair` (init parameter `pair: MenuBarPair? = nil`, last). `MenuBarLabel` renders pairs per the Network draft's rules.
  - `ValueRow(label:value:)`, with both a `LocalizedStringResource` and a `String` initialiser.
  - `DropdownMenuItem.openApplication(id:title:bundleIdentifier:)`. CPU adopts it.
- **SystemKit:** `Processes.allPIDs()` and `Processes.name(of:)` become internal.
- **App:**
  - `ItemSettingsPane` shows only a switch, titled `warningSwitchTitle ?? "Highlight in red"`, when `!rule.hasAdjustableThreshold`.
  - The Temperature-unit `SettingsPicker` is un-hidden in General, backed by `SettingsModel.temperatureUnit`, which reloads the controller.
  - `Info.plist` gains `NSLocationUsageDescription`, with the text in the Network draft.

**Tests (named; assertions are in the drafts' "Task 0 needs"):**
- `onOffRuleTriggersAtOneOnly`
- `bytesFormatsMemoryInBinaryUnits` (`bytes(16 << 30, style: .memory, en_US) == "16 GB"`)
- `bytesFormatsFilesInDecimalUnits` (`bytes(494_000_000_000, en_US) == "494 GB"`; `bytes(-1) == bytes(0)`)
- `currentTemperatureUnitMatchesInstanceProperty`
- `pairedAccessibilityValueReadsBothHalves`
- `pairDoesNotChangeSingleValueItems`
- `valueRowShowsDashForNil`
- `openApplicationItemLogsWhenAppMissing`
- `registryOrderIsCPUMemorySensorsNetworkDiskBattery`

- [ ] **Step 1:** Write all the tests above; run `swift test`. Expected: compile failures.
- [ ] **Step 2:** Implement the GaugeCore, GaugeUI and SystemKit additions; run `swift test`. Expected: PASS.
- [ ] **Step 3:** Add the Package targets, placeholders and registry, and the App changes. Run `swift test`, `scripts/lint.sh` and xcodebuild. Expected: all green, and the app runs with only CPU visible.
- [ ] **Step 4:** Commit `feat: scaffold Plan 2 feature modules and shared parts`.

---
### Task 1: Memory

The Memory feature has one menu bar item, **Memory: used %**. High pressure shows only through the warning colour (native-ui §7.3, §7.4). It also has the Memory dropdown from native-ui §5.2. It copies CPUFeature's layout: `MemoryMonitor`, plus `Reader/`, `Model/` and `Views/`, `MemoryPreferences`, and a `.memoryFeature` bundle helper.

Sources (parent spec §5.5): `host_statistics64(HOST_VM_INFO64)`, `sysctl vm.swapusage` and `kern.memorystatus_vm_pressure_level`, plus `ProcessInfo.physicalMemory` for the total. Top processes use `proc_pid_rusage(RUSAGE_INFO_V4).ri_phys_footprint`, the figure Activity Monitor's Memory column shows. It has the same own-processes-only limit as CPU.

Definitions follow Activity Monitor. All counts are pages × `pageSize`:
- **App** = internal − purgeable, saturating at 0.
- **Wired** = wire.
- **Compressed** = compressor.
- **Cached** = external + purgeable.
- **Used** = App + Wired + Compressed.
- **usedFraction** = used ÷ physical, clamped to 0...1, and 0 when physical is 0.
- **pressureFraction** = (Wired + Compressed) ÷ physical, clamped to 0...1. See Open question 1.
- **Pressure level**: kernel 1 → `.normal`, 2 → `.warning`, 4 → `.critical`, anything else → `nil`.

Memory figures are instantaneous, so there is no baseline: the first successful sample is shown right away.

Shared test fixture (in `Tests/MemoryFeatureTests/Support/FakeMemoryReader.swift`): page size 16 384 and physical 16 GiB (1 048 576 pages). The default pages are internal 327 680 (5 GiB), purgeable 65 536 (1 GiB), wired 131 072 (2 GiB), compressor 65 536 (1 GiB), external 196 608 (3 GiB) and free 262 144. That gives App 4 GiB, Wired 2 GiB, Compressed 1 GiB, Cached 4 GiB and Used 7 GiB, so **usedFraction 0.4375** and **pressureFraction 0.1875**.

---

#### Task 1.1: SystemKit memory readers

**Files:**
- Create: `Packages/GaugeKit/Sources/SystemKit/Memory/HostMemory.swift`, `.../SystemKit/Memory/ProcessMemory.swift`
- Test: `Packages/GaugeKit/Tests/SystemKitTests/Memory/HostMemoryTests.swift`

**Interfaces:**
- Consumes: `SystemKitError.kernel(operation:code:)`. It also uses `Processes.allPIDs()` and `Processes.name(of:)`, which Task 0 makes `internal` (see Task 0 needs).
- Produces:
  ```swift
  public struct VMStatistics: Sendable, Equatable {   // page counts, all UInt64
      public let pageSize, freePages, wiredPages, internalPages, externalPages,
                 purgeablePages, compressorPages: UInt64
      public init(pageSize:freePages:wiredPages:internalPages:externalPages:purgeablePages:compressorPages:)
  }
  public struct SwapUsage: Sendable, Equatable { public let totalBytes, usedBytes: UInt64; public init(totalBytes:usedBytes:) }
  public enum HostMemory {
      public static func statistics() throws -> VMStatistics      // host_statistics64 + host_page_size
      public static func swapUsage() throws -> SwapUsage          // sysctl vm.swapusage (xsw_usage)
      public static func pressureLevel() throws -> Int32          // sysctl kern.memorystatus_vm_pressure_level
  }
  public struct ProcessMemoryFootprint: Sendable, Equatable, Identifiable {
      public let pid: Int32; public let name: String; public let bytes: UInt64
      public var id: Int32 { pid }
      public init(pid:name:bytes:)
  }
  extension Processes { public static func memoryFootprints() -> [ProcessMemoryFootprint] }  // skips pids that fail
  ```

- [ ] **Step 1: Write the failing tests** (these are not tagged `.hardware`: Mach, sysctl and libproc all work on CI VMs, following the `HostCPUTests` convention)
  ```swift
  @Test func statisticsArePlausible() throws {
      let stats = try HostMemory.statistics()
      #expect([4096, 16384].contains(stats.pageSize))
      #expect(stats.wiredPages > 0)
      #expect((stats.wiredPages + stats.compressorPages) * stats.pageSize <= ProcessInfo.processInfo.physicalMemory)
  }
  @Test func swapUsedNeverExceedsTotal() throws {
      let swap = try HostMemory.swapUsage()
      #expect(swap.usedBytes <= swap.totalBytes)
  }
  @Test func pressureLevelIsAKernelValue() throws { #expect([1, 2, 4].contains(try HostMemory.pressureLevel())) }
  @Test func footprintsIncludeThisProcess() {
      let mine = Processes.memoryFootprints().first { $0.pid == getpid() }
      #expect((mine?.bytes ?? 0) > 0)
      #expect(mine?.name.isEmpty == false)
  }
  ```
- [ ] **Step 2: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-memory --filter HostMemoryTests`. Expected: the build fails because `HostMemory` is undefined.
- [ ] **Step 3: Implement** the `HostMemory.swift` and `ProcessMemory.swift` signatures above.
  - Cache `mach_host_self()` in a `private static let`, as `HostCPU` does.
  - Get the page size from `host_page_size(host, &size)`, not from the C global `vm_kernel_page_size`, because Swift 6 rejects reading a mutable C global.
  - `statistics()` calls `host_statistics64(host, HOST_VM_INFO64, …, HOST_VM_INFO64_COUNT)` and throws `.kernel(operation: "host_statistics64", code:)` when that fails.
  - The sysctl helpers use `sysctlbyname` and throw `.kernel(operation: "sysctl <name>", code: errno)`.
  - The footprint is `ri_phys_footprint`.
- [ ] **Step 4: Run** the same command. Expected: 4 tests pass.
- [ ] **Step 5: Commit**: `git add Packages/GaugeKit/Sources/SystemKit/Memory Packages/GaugeKit/Tests/SystemKitTests/Memory && git commit -m "feat(systemkit): read VM statistics, swap, pressure level and process footprints"`

#### Task 1.2: Reader, calculator and model

**Files:**
- Create: `Sources/MemoryFeature/Reader/MemoryReading.swift`, `Reader/MemoryCalculator.swift`, `Model/MemoryModel.swift` and `LocalizedStringResource+Module.swift` (with `static var memoryFeature`)
- Create: `Sources/MemoryFeature/Resources/Localizable.xcstrings`. It starts empty, and each later sub-task adds its own strings.
- Test: `Tests/MemoryFeatureTests/Support/FakeMemoryReader.swift`, `MemoryCalculatorTests.swift`, `MemoryModelTests.swift`

All paths are under `Packages/GaugeKit/`.

**Interfaces:**
- Consumes: Task 1.1's types; `RingBuffer`, `SampleStatus`, `LoadState` and `Log` from GaugeCore.
- Produces:
  ```swift
  public enum MemoryPressure: Sendable, Equatable { case normal, warning, critical
      public init?(kernelLevel: Int32) }
  public struct MemoryUsage: Sendable, Equatable {
      public let physicalBytes, appBytes, wiredBytes, compressedBytes, cachedBytes, usedBytes: UInt64
      public let usedFraction, pressureFraction: Double }
  public struct MemorySnapshot: Sendable, Equatable {
      public let statistics: VMStatistics; public let physicalBytes: UInt64
      public let swap: SwapUsage?; public let pressure: MemoryPressure?    // nil when that sysctl failed
      public let processes: [ProcessMemoryFootprint]; public let timestamp: ContinuousClock.Instant }
  public protocol MemoryReading: Sendable { func read(includeProcesses: Bool) throws -> MemorySnapshot }
  public struct SystemMemoryReader: MemoryReading { public init() }   // throws only if statistics() throws
  func memoryUsage(from statistics: VMStatistics, physicalBytes: UInt64) -> MemoryUsage
  func topProcesses(_ footprints: [ProcessMemoryFootprint], limit: Int) -> [ProcessMemoryFootprint]
  @MainActor @Observable public final class MemoryModel {
      static let failuresUntilUnavailable = 3
      public private(set) var usage: MemoryUsage?
      public private(set) var swap: SwapUsage?
      public private(set) var pressure: MemoryPressure?
      public private(set) var history: RingBuffer<Double>          // usedFraction, for the menu bar graph
      public private(set) var pressureHistory: RingBuffer<Double>  // pressureFraction, for the dropdown
      public private(set) var topProcesses: [ProcessMemoryFootprint]
      public private(set) var status: SampleStatus                 // .stale before the first read
      public var includeProcesses: Bool          // switching it on clears hasProcessSample
      public private(set) var hasProcessSample: Bool
      @ObservationIgnored var processLimit = 5
      var displayedUsage: MemoryUsage? { get }   // nil while .unavailable
      var processesLoadState: LoadState { get }  // LoadState(status:hasData: hasProcessSample)
      public init(reader: any MemoryReading, historyCapacity: Int = 300)
      public func reset(); public func sample() async }
  ```

- [ ] **Step 1: Write the fake.** `FakeMemoryReader` copies `FakeCPUReader`: a locked script, an `includeProcessesRequests` log, and it throws `ReadFailure` once exhausted. Add `func memorySnapshot(internalPages: UInt64 = 327_680, purgeablePages: UInt64 = 65_536, wiredPages: UInt64 = 131_072, compressorPages: UInt64 = 65_536, swap: SwapUsage? = SwapUsage(totalBytes: 2 << 30, usedBytes: 1 << 30), pressure: MemoryPressure? = .normal, processes: [ProcessMemoryFootprint] = [], at seconds: Int) -> MemorySnapshot`, using the fixture above.
- [ ] **Step 2: Write the failing calculator tests**
  - `usageFollowsActivityMonitorDefinitions`: App 4 GiB, Wired 2 GiB, Compressed 1 GiB, Cached 4 GiB, Used 7 GiB, `usedFraction == 0.4375`, `pressureFraction == 0.1875`.
  - `appMemoryNeverUnderflows`: purgeable 400 000 with internal 327 680 gives `appBytes == 0`.
  - `fractionsClampToOne`: wired 2 000 000 pages gives `usedFraction == 1` and `pressureFraction == 1`.
  - `zeroPhysicalMemoryGivesZeroFractions`: physical 0 gives both fractions `== 0`, not NaN.
  - `pressureLevelMapsKernelValues`: 1 → `.normal`, 2 → `.warning`, 4 → `.critical`, and 0, 3 and 8 → `nil`.
  - `topProcessesSortByFootprintThenPid`: [(1,100), (2,300), (3,200), (4,300)] with limit 3 gives pids [2, 4, 3], and limit 0 gives [].
- [ ] **Step 3: Write the failing model tests**
  - `firstSuccessfulSampleIsShownRightAway`: `status == .ok`, `usage?.usedFraction == 0.4375`, `history.elements == [0.4375]`, `pressureHistory.elements == [0.1875]`, `pressure == .normal`.
  - `failedReadKeepsLastValueAsStale`: ok then fail gives `.stale` and keeps the same `usage`. Two more failures give `.unavailable` and `displayedUsage == nil`.
  - `firstReadFailureIsUnavailable`.
  - `recoveryAfterUnavailableReturnsToOk`.
  - `outOfOrderSnapshotIsIgnored`: a sample at 5 s, then one at 3 s with wired 0, gives `history.count == 1` and unchanged usage.
  - `missingSwapAndPressureDoNotFailTheSample`: `swap: nil, pressure: nil` gives `status == .ok`, `swap == nil` and `pressure == nil`.
  - `processesSampledOnlyWhenRequested`: the reader log is `[false, true]` after toggling `includeProcesses`. `topProcesses` is limited by `processLimit`. `hasProcessSample` is false after the first sample and true after the second.
  - `turningProcessesOnClearsHasProcessSample`, and `processesLoadState == .loading` until then.
- [ ] **Step 4: Run** `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-memory --filter MemoryFeatureTests`. Expected: the build fails.
- [ ] **Step 5: Implement.**
  - `SystemMemoryReader.read` calls `HostMemory.statistics()` (which throws) and uses `ProcessInfo.processInfo.physicalMemory`.
  - `swapUsage()` and `pressureLevel()` are wrapped in `try?`; pressure goes through `MemoryPressure(kernelLevel:)`.
  - Processes come from `Processes.memoryFootprints()` only when `includeProcesses` is true.
  - The model reads off the main actor with `Task.detached(priority: .utility)`, as `CPUModel.read` does. It drops a snapshot whose timestamp is not after the last recorded one, and logs only on status changes. It has no minimum interval and no baseline.
- [ ] **Step 6: Run** the same command. Expected: all pass.
- [ ] **Step 7: Commit**: `git add Packages/GaugeKit/Sources/MemoryFeature Packages/GaugeKit/Tests/MemoryFeatureTests && git commit -m "feat(memory): reader, usage calculator and model"`

#### Task 1.3: Dropdown views

**Files:**
- Create: `Sources/MemoryFeature/Views/MemoryDetailView.swift`, `Views/MemoryPressureTile.swift`, `Views/MemoryBreakdownTile.swift` (bar plus rows), `Views/MemoryProcessesTile.swift`, `Views/MemoryDetailPreviews.swift` and `Model/MemoryPressure+Display.swift`
- Modify: `Resources/Localizable.xcstrings`
- Test: `Tests/MemoryFeatureTests/MemoryDetailViewTests.swift`

**Interfaces:**
- Consumes: `MemoryModel` from 1.2. `MemoryPreferences.topProcessCount` (from 1.4) is passed in as an `Int`, so 1.3 doesn't depend on 1.4's type. From GaugeUI: `DropdownContainer`, `DropdownHeader`, `Tile`, `HistoryChart`, `ChartSeries`, `LegendRow`, `LegendItem`, `ProcessRow`, `ProcessIconCache`, `LoadingIndicator` and `GaugeColor.memoryApp/.memoryWired/.memoryCompressed/.memoryPressure`. From the shared additions: `Formatters.bytes`.
- Produces:
  ```swift
  struct MemoryDetailView: View { enum TileKind { case pressure, breakdown, processes }
      init(model: MemoryModel, topProcessCount: Int)
      static func visibleTiles(topProcessCount: Int) -> [TileKind]
      static func context(for usage: MemoryUsage) -> String }          // "7 GB of 16 GB used"
  extension MemoryPressure { var title: LocalizedStringResource; var color: Color }
  struct BreakdownSegment: Equatable { let id: String; let color: Color; let fraction: Double }
  struct MemoryBreakdownTile: View { static func segments(for usage: MemoryUsage) -> [BreakdownSegment]
      static func swapText(_ swap: SwapUsage?) -> String }
  struct MemoryProcessesTile: View { static var qualifier: String }   // "Memory"
  ```

Layout (native-ui §5.1, §5.2):
- **Header**: `Memory`, then `context(for:)`, then `Formatters.percent(usedFraction)` with `unit: nil`, as CPU does. `isLoading` is set while the state is `.loading`.
- **Pressure tile**: `Tile(title: "Pressure", qualifier: <level title, or "—" when the level is nil>)`, then a `HistoryChart` with one series, `pressureHistory`, over range `0...1` with `stacked: false`, label "Memory pressure history" and `isAvailable: usage != nil`. The whole series takes the current level's colour (Open question 2). Below it, `LegendRow([LegendItem(color: level colour, label: "Pressure", value: percent(pressureFraction))])`.
- **Breakdown tile**: `Tile(title: "Breakdown")`. It holds a 6 pt capsule stacked bar of `segments(for:)` on a quaternary track, with an accessibility label giving each part and its size. Then come `LabeledContent`-style rows (App, Wired, Compressed, each with a dot in its colour), then a divider, then "Swap Used" with `swapText`. The bar dims when the data is unavailable.
- **Processes tile**: copies `CPUProcessesTile` exactly, including the loading, unavailable and empty states, the 3-row spinner height and the own-processes footnote. Each row's value is `Formatters.bytes(Int64(bytes), style: .memory)`, and the tile calls `ProcessIconCache.shared.retain(pids:)`.

- [ ] **Step 1: Write the failing tests**
  - `headerContextSaysUsedOfTotal`: `context(for: fixtureUsage) == "\(Formatters.bytes(7 << 30, style: .memory)) of \(Formatters.bytes(16 << 30, style: .memory)) used"`.
  - `visibleTilesFollowThePreferences`: 5 → `[.pressure, .breakdown, .processes]`, and 0 → `[.pressure, .breakdown]`.
  - `breakdownSegmentsArePhysicalFractionsInOrder`: ids `["app", "wired", "compressed"]`, fractions `[0.25, 0.125, 0.0625]`, colours `[GaugeColor.memoryApp, .memoryWired, .memoryCompressed]`.
  - `breakdownSegmentsScaleDownWhenOverfull`: parts that add up to more than physical are scaled so their sum is `1` (within 1e-9) and keep their ratios.
  - `breakdownSegmentsAreEmptyForZeroPhysical`.
  - `pressureTitleAndColourFollowTheLevel`: the titles are "Normal", "Warning" and "Critical"; the colours are `GaugeColor.memoryPressure`, `.yellow` and `.red`.
  - `swapTextShowsDashWhenUnknown`: `swapText(nil) == "—"`, and `swapText(SwapUsage(totalBytes: 0, usedBytes: 0)) == Formatters.bytes(0, style: .memory)`.
  - `processesQualifierNamesTheUnit`: `MemoryProcessesTile.qualifier == "Memory"`.
- [ ] **Step 2: Run** the `MemoryFeatureTests` command. Expected: FAIL.
- [ ] **Step 3: Implement** the views above.
  - Every string goes through `bundle: .module` or `.memoryFeature`.
  - Add these catalog entries: "Memory", "%@ of %@ used", "Pressure", "Normal", "Warning", "Critical", "Memory pressure history", "Breakdown", "App", "Wired", "Compressed", "Swap Used", "Top Processes", "No processes to show", "No data", "Processes of other users and the system aren't shown." and "Memory breakdown" (the bar's accessibility label).
  - Previews copy `CPUDetailPreviews` with a `PreviewMemoryReader` and cover four cases: normal, critical, unavailable, and no swap.
- [ ] **Step 4: Run** the same command. Expected: PASS.
- [ ] **Step 5: Commit**: `git add Packages/GaugeKit/Sources/MemoryFeature Packages/GaugeKit/Tests/MemoryFeatureTests && git commit -m "feat(memory): dropdown with pressure graph, breakdown, swap and top processes"`

#### Task 1.4: MemoryMonitor, menu bar item and settings

**Files:**
- Create: `Sources/MemoryFeature/MemoryMonitor.swift`, `MemoryPreferences.swift` and `Views/MemorySettingsView.swift`
- Modify: `Resources/Localizable.xcstrings`
- Test: `Tests/MemoryFeatureTests/MemoryMonitorTests.swift`, `MemoryPreferencesTests.swift` and `SystemMemoryReaderTests.swift`

**Interfaces:**
- Consumes: 1.2 and 1.3. From the shared additions: `WarningRule.onOff(defaultEnabled:)`, `MenuBarItem(... warningSwitchTitle:)` and `DropdownMenuItem.openApplication(id:title:bundleIdentifier:)`.
- Produces: `public final class MemoryMonitor: Feature` with `public convenience init(reader: any MemoryReading = SystemMemoryReader())` and `init(reader:preferences:)`. Also `static func menuBarReading(_ model: MemoryModel) -> MemoryBarReading`, which returns `MenuBarReading`, and `@MainActor @Observable final class MemoryPreferences` with `static let topProcessCountChoices = [0, 3, 5, 10]`, `var topProcessCount: Int`, `onChange` and `init(defaults:)`.

The `MenuBarItem` values:
- `id: "memory"`, title and caption "Memory".
- summary: "Memory in use. Turns red when memory pressure is high."
- `symbolName: "memorychip"`, `tint: .green`, `defaultEnabled: true`, all five styles.
- `widestValueText: Formatters.percent(1)`.
- `warningRule: .onOff(defaultEnabled: true)`, with `warningSwitchTitle: "Highlight when memory pressure is high"` (native-ui §7.4).

The reading:
- `valueText` is `Formatters.percent(usedFraction)`, and `fraction` is `usedFraction`.
- `history` is `model.history.elements`, with `historyRange: 0...1`.
- `warningValue` is `1` when the pressure is `.critical`, `0` when it is `.normal` or `.warning`, and `nil` when the pressure is unknown or the data is unavailable.

- [ ] **Step 1: Write the failing tests**
  - `contributesOneMemoryItemInEveryStyle`:
    - `MemoryMonitor.id == "memory"`, `symbolName == "memorychip"`, `String(localized: displayName) == "Memory"`.
    - The item ids are `["memory"]`, `supportedStyles == MenuBarStyle.allCases` and `widestValueText == Formatters.percent(1)`.
    - `warningRule == .onOff(defaultEnabled: true)`, `defaultEnabled`, and `String(localized: item.warningSwitchTitle!) == "Highlight when memory pressure is high"`.
  - `menuBarReadingIsUnavailableUntilFirstSample`: `valueText == nil` and `warningValue == nil`.
  - `menuBarReadingShowsUsedPercent`: after one sample of the fixture, `valueText == Formatters.percent(0.4375)`, `fraction == 0.4375` and `history == [0.4375]`.
  - `warningTriggersOnlyAtCriticalPressure`: for each of `.normal`, `.warning`, `.critical` and `nil`, `rule.isTriggered(value: reading.warningValue, threshold: rule.defaultThreshold, enabled: true)` is `[false, false, true, false]`.
  - `detailVisibilityTogglesProcessSampling`, `zeroTopProcessesNeverSamplesProcesses` and `raisingTheProcessCountWhileOpenSamplesNow`: these copy the CPU monitor tests and use the same `waitUntil` helper.
  - `menuItemsOpenActivityMonitor`: `menuItems.map(\.id) == ["activityMonitor"]`, and the title is "Open Activity Monitor…".
  - `MemoryPreferencesTests`: copy CPU's tests with the key `memory.topProcessCount`, default 5, and 7 rejected. Check that `onChange` is called once per change.
  - `SystemMemoryReaderTests.realReaderIsPlausible` (untagged): `usedFraction` is in `0...1`, `physicalBytes == ProcessInfo.processInfo.physicalMemory`, and `processes.isEmpty` when `includeProcesses` is false.
- [ ] **Step 2: Run** the `MemoryFeatureTests` command. Expected: FAIL.
- [ ] **Step 3: Implement.**
  - `MemoryMonitor` copies `CPUMonitor`'s structure line for line: start/stop, `detailDidOpen`/`detailDidClose`, `applyPreferences`, `preferencesDidChange` and `sampleNow`.
  - `detailView` is `AnyView(MemoryDetailView(model:topProcessCount: preferences.topProcessCount))`, wrapped so it observes the preferences.
  - `MemorySettingsView` is one `SettingsPicker` titled "Top processes", whose "None" option stands for 0.
  - `isAvailable` is `true`.
  - Add the strings to the catalog.
- [ ] **Step 4: Run** the same command. Expected: all `MemoryFeatureTests` pass. Then run `--filter HostMemoryTests`. Expected: PASS.
- [ ] **Step 5: Commit**: `git add Packages/GaugeKit/Sources/MemoryFeature Packages/GaugeKit/Tests/MemoryFeatureTests && git commit -m "feat(memory): menu bar item, monitor and dropdown settings"`

---

#### Task 0 inputs from this task (Memory)

**Package.swift**
```swift
.target(name: "MemoryFeature", dependencies: ["GaugeCore", "GaugeUI", "SystemKit"],
        resources: [.process("Resources/Localizable.xcstrings")]),
.testTarget(name: "MemoryFeatureTests", dependencies: ["MemoryFeature", "GaugeCore", "GaugeUI", "SystemKit"]),
// GaugeFeatures dependencies gain "MemoryFeature"
```
Task 0 also creates an empty `Sources/MemoryFeature/Resources/Localizable.xcstrings` and a placeholder source file, so that the package resolves before Task 1 lands.

**Registry**: `FeatureRegistry.makeAll()` becomes `[CPUMonitor(), MemoryMonitor(), …]`. Memory goes second, as in parent spec §5.3.

**Shared additions** (Task 0 builds these once, with tests):
1. **GaugeCore `WarningRule`**: a switch-only rule.
   - `public static func onOff(defaultEnabled: Bool) -> WarningRule` returns `comparison: .above, range: 1...1, step: 1, defaultThreshold: 1`.
   - `public var hasAdjustableThreshold: Bool { range.lowerBound < range.upperBound }`.
   - Test: `onOffRuleTriggersAtOneOnly`. `isTriggered(value: 1, threshold: 1, enabled: true)` is true; value 0 is false; value nil is false.
2. **GaugeUI `MenuBarItem`**: a new init parameter `warningSwitchTitle: LocalizedStringResource? = nil`, stored as `public let`. **App `ItemSettingsPane.warningRow`**: when `!rule.hasAdjustableThreshold`, show only `Toggle(item.warningSwitchTitle ?? "Highlight in red", isOn: warningEnabledBinding)` with no slider. Native-ui §7.4 requires a switch for Memory, and today's pane always draws a slider.
3. **GaugeCore `Formatters.bytes`**: `public static func bytes(_ count: Int64, style: ByteCountFormatStyle.Style = .file, locale: Locale = .autoupdatingCurrent) -> String`, using `ByteCountFormatStyle(style:allowedUnits: .all, spellsOutZero: false, includesActualByteCount: false, locale:)`. Memory uses `.memory`; Disk can use `.file`. Test: `bytesFormatsMemoryInBinaryUnits`, where `bytes(16 << 30, style: .memory, locale: en_US) == "16 GB"`.
4. **GaugeUI `DropdownMenuItem.openApplication`**: `public static func openApplication(id: String, title: LocalizedStringResource, bundleIdentifier: String) -> DropdownMenuItem`. It moves `CPUMonitor.openActivityMonitor`'s logic into GaugeUI, including logging when the app is missing or fails to open. CPU can adopt it later. If Task 0 drops it, Memory copies CPU's 15-line `openActivityMonitor` instead.
5. **SystemKit `Processes`**: change `allPIDs()` and `name(of:)` from `private` to `internal`, so that `SystemKit/Memory/ProcessMemory.swift` can reuse them without duplicating code. This is a two-word change to `Mach/Processes.swift`.

#### Review Focus

1. **The pressure sysctl is missing or returns an unexpected value** (VM or future macOS). The sample must still succeed: no warning, and the status word shows "—". Pinned by `missingSwapAndPressureDoNotFailTheSample`, `pressureLevelMapsKernelValues` and `warningTriggersOnlyAtCriticalPressure` (the `nil` case).
2. **No swap in use** (a fresh boot or a machine with plenty of RAM): `vm.swapusage` reports a total of 0. The row must show a zero size, not "—" and not a failure. Pinned by `swapTextShowsDashWhenUnknown` and `swapUsedNeverExceedsTotal`.
3. **Counters briefly inconsistent** under heavy paging: purgeable can exceed internal, or the parts can add up to more than physical memory. That must not underflow, produce NaN or overfill the bar. Pinned by `appMemoryNeverUnderflows`, `fractionsClampToOne`, `zeroPhysicalMemoryGivesZeroFractions` and `breakdownSegmentsScaleDownWhenOverfull`.
4. **`host_statistics64` failing mid-session**: the last value is kept as stale, it goes unavailable after 3 failures, and it recovers afterwards. Pinned by `failedReadKeepsLastValueAsStale` and `recoveryAfterUnavailableReturnsToOk`.
5. **Process enumeration cost when the popover is closed** (the budget is under 1% CPU): footprints are read only while the dropdown is open and the count is above 0. Pinned by `processesSampledOnlyWhenRequested`, `detailVisibilityTogglesProcessSampling` and `zeroTopProcessesNeverSamplesProcesses`.

#### Open questions

1. **What does the pressure graph plot?** The kernel exposes only a 3-step level, so a graph needs a continuous value, and no spec defines one. **Recommended:** (Wired + Compressed) ÷ physical, computed from `HOST_VM_INFO64`, which stays within the spec's listed sources. The alternative is `100 − kern.memorystatus_level`, which adds a fourth source that neither spec lists.
2. **Should the graph change colour per sample or as a whole?** "green → yellow → red" could mean that each stretch of history keeps the colour it had at the time, which would need a new segmented-colour chart in GaugeUI. **Recommended:** colour the whole series by the current level using the existing `HistoryChart`, with the level word in the tile's qualifier.
3. **How is "used" defined, for the header and the menu bar %?** Parent spec §2 names the breakdown but gives no formula. **Recommended:** follow Activity Monitor's "Memory Used", which is App + Wired + Compressed. Cached files are left out, so the percentage matches what users see in Activity Monitor.

---

### Task 2: Sensors (SensorsFeature / SensorsMonitor)

Two menu bar items, **Temperature** (the hottest CPU/GPU/SoC sensor) and **Fans** (the fastest fan's rpm), both opening one Sensors dropdown (native-ui §5.2): a hottest-temperature history, grouped temperatures with "Show all N sensors", and fans with an rpm bar from min to max. The data comes from the existing `SMCConnection` and `HIDSensors`, and the labels from a bundled `SensorLabels.json` (menubar §5.4). No third-party data: every label in the JSON comes from `sensor-probe` observations on the maintainer's Mac16,5 (method in `docs/SENSOR_LABELS.md`).

Run every test step with `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-sensors --filter <Suite>`. Hardware tests carry `.tags(.hardware), .enabled(if: !skipHardware)` (copy `Tests/SystemKitTests/Support/Hardware.swift` to `Tests/SensorsFeatureTests/Support/Hardware.swift`).

#### Task 2.1: SystemKit sensor wrappers

**Files:**
- Create: `Packages/GaugeKit/Sources/SystemKit/Sensors/SMCFans.swift`, `SMCTemperatures.swift`, `HardwareModel.swift`
- Test: `Packages/GaugeKit/Tests/SystemKitTests/Sensors/SMCFansTests.swift`, `SMCTemperaturesTests.swift`, `HardwareModelTests.swift`

**Interfaces:**
- Consumes: `SMCConnection` (`keyCount()`, `allKeys()`, `read(_:) -> SMCValue`), `SMCKey(_ string:)`, `SMCValue.number`, `SystemKitError`.
- Produces:
  - `public struct FanReading: Sendable, Equatable { public let index: Int; public let rpm: Double; public let minimumRPM: Double; public let maximumRPM: Double; public init(...) }`
  - `public enum SMCFans { public static func count(using: SMCConnection) -> Int; public static func read(using: SMCConnection) throws -> [FanReading]; static func keys(forFan: Int) -> (actual: SMCKey, minimum: SMCKey, maximum: SMCKey); static let maximumFanCount = 10 }`
  - `public enum SMCTemperatures { public static func discoverKeys(using: SMCConnection) throws -> [SMCKey]; public static func read(_ keys: [SMCKey], using: SMCConnection) -> [SMCKey: Double]; static func isTemperatureKey(_ key: SMCKey, type: SMCKey) -> Bool; static let numericTypes: Set<String> = ["flt ", "ioft", "sp78"] }`
  - `public enum HardwareModel { public static func identifier() -> String? }` (`sysctlbyname("hw.model")`, for example `"Mac16,5"`).

- [ ] **Step 1: Write the failing tests**

```swift
@Test func fanKeysFollowTheSMCNaming() {
    let keys = SMCFans.keys(forFan: 1)
    #expect(keys.actual.description == "F1Ac")
    #expect(keys.minimum.description == "F1Mn")
    #expect(keys.maximum.description == "F1Mx")
}
@Test func onlyNumericTKeysAreTemperatures() {
    #expect(SMCTemperatures.isTemperatureKey(SMCKey("TB0T")!, type: SMCKey("flt ")!))
    #expect(SMCTemperatures.isTemperatureKey(SMCKey("TG0B")!, type: SMCKey("ioft")!))
    #expect(!SMCTemperatures.isTemperatureKey(SMCKey("F0Ac")!, type: SMCKey("flt ")!))
    #expect(!SMCTemperatures.isTemperatureKey(SMCKey("TB0T")!, type: SMCKey("ui8 ")!))
}
@Test(.tags(.hardware), .enabled(if: !skipHardware)) func fansArePlausible() throws {
    let fans = try SMCFans.read(using: SMCConnection())
    #expect(fans.allSatisfy { $0.minimumRPM <= $0.maximumRPM && $0.rpm >= 0 })
}
@Test(.tags(.hardware), .enabled(if: !skipHardware)) func temperatureKeysExistAndReadPlausibly() throws {
    let smc = try SMCConnection()
    let keys = try SMCTemperatures.discoverKeys(using: smc)
    #expect(!keys.isEmpty)
    #expect(SMCTemperatures.read(keys, using: smc).values.allSatisfy { (-20...150).contains($0) })
}
@Test func hardwareModelLooksLikeAMacIdentifier() {
    #expect(HardwareModel.identifier()?.contains(",") == true)  // Mach sysctl works on VMs, so not tagged
}
```

- [ ] **Step 2: Run** `--filter "SystemKitTests.(SMCFansTests|SMCTemperaturesTests|HardwareModelTests)"`. Expected: FAIL, "cannot find 'SMCFans' in scope".
- [ ] **Step 3: Implement.** `count` reads `FNum` and returns 0 when the key is missing (fanless Macs), clamped to `maximumFanCount` because the key names hold one digit. `read` reads the three `flt ` keys per fan and throws if any fails. `discoverKeys` enumerates `allKeys()` once, keeps keys starting with "T" whose `read(_:)` type is in `numericTypes`, in table order. `read(_:using:)` skips keys that throw or decode to `nil`.
- [ ] **Step 4: Run the tests again.** Expected: PASS (the hardware tests run on the maintainer's Mac).
- [ ] **Step 5: Commit** `git add Packages/GaugeKit/Sources/SystemKit/Sensors Packages/GaugeKit/Tests/SystemKitTests/Sensors && git commit -m "feat(systemkit): read SMC fans, temperature keys and the hardware model"`

#### Task 2.2: Labelling, aggregation and the reader

**Files:**
- Create: `Sources/SensorsFeature/LocalizedStringResource+Module.swift` (`.sensorsFeature`, copied from CPU), `Reader/SensorLabels.swift`, `Reader/SensorAggregation.swift`, `Reader/SensorReading.swift`, `Resources/SensorLabels.json`, `Resources/Localizable.xcstrings`
- Create: `docs/SENSOR_LABELS.md` (the method for adding a model: run `swift run --package-path Packages/GaugeKit sensor-probe -t -w 2` and `-p T -w 2`, load one subsystem at a time, keep a key only if it tracks that load, and add a JSON rule. Never use another app's sensor data.)
- Test: `Tests/SensorsFeatureTests/SensorLabelsTests.swift`, `SensorAggregationTests.swift`, `SystemSensorReaderTests.swift`, `Support/FakeSensorReader.swift`, `Support/Hardware.swift`

**Interfaces:**
- Consumes: Task 2.1 `FanReading`, `SMCFans`, `SMCTemperatures`, `HardwareModel`; `HIDSensors.temperatures() -> [HIDTemperatureSensor]`.
- Produces:
  - `public enum SensorCategory: String, Sendable, CaseIterable, Comparable { case cpu, gpu, soc, memory, storage, battery, other }`. Case order is the display order. `static let hottestCategories: Set<SensorCategory> = [.cpu, .gpu, .soc]`, `static let groupedCases` = every case except `.other`, and `var displayName: LocalizedStringResource` ("CPU", "GPU", "SoC", "Memory", "Storage", "Battery", "Other").
  - `public enum SensorSource: String, Sendable, Codable { case hid, smc }`
  - `public struct Sensor: Identifiable, Sendable, Equatable { public let id: String /* "hid:PMU tdie1", "smc:TB0T" */; public let rawKey: String; public let source: SensorSource; public let label: String; public let category: SensorCategory; public let celsius: Double }`
  - `struct SensorLabelRule: Decodable, Sendable, Equatable { let source: SensorSource; let match: Match /* .exact, .prefix */; let pattern: String; let label: String; let category: String /* a SensorCategory raw value or "ignore" */; let numberOffset: Int? }`
  - `struct SensorLabelTable: Decodable, Sendable { let version: Int; let generic: [SensorLabelRule]; let models: [String: [SensorLabelRule]] }`
  - `struct SensorLabeller: Sendable { init(table: SensorLabelTable, model: String?); static func bundled(model: String?) -> SensorLabeller; func label(source: SensorSource, rawName: String) -> (name: String, category: SensorCategory)? /* nil = ignored */ }`
  - `func makeSensors(hid: [HIDTemperatureSensor], smc: [String: Double], labeller: SensorLabeller) -> [Sensor]`
  - `func smcKeysToRead(discovered: [String], labeller: SensorLabeller, includeAll: Bool) -> [String]`
  - `func hottestSensor(_ sensors: [Sensor]) -> Sensor?`
  - `struct SensorGroup: Identifiable, Equatable { let category: SensorCategory; let averageCelsius: Double; let count: Int; var id: SensorCategory }`, `func sensorGroups(_ sensors: [Sensor], hidden: Set<SensorCategory>) -> [SensorGroup]`
  - `func fanFraction(_ fan: FanReading) -> Double?`, `func fastestFan(_ fans: [FanReading]) -> FanReading?`
  - `public struct SensorInventory: Sendable, Equatable { public let hasTemperatures: Bool; public let fanCount: Int }`
  - `public struct SensorSnapshot: Sendable, Equatable { public let sensors: [Sensor]; public let fans: [FanReading]; public let timestamp: ContinuousClock.Instant }`
  - `public protocol SensorReading: Sendable { func inventory() -> SensorInventory; func read(includeAll: Bool) throws -> SensorSnapshot }`
  - `public final class SystemSensorReader: SensorReading { public init(labeller: SensorLabeller = .bundled(model: HardwareModel.identifier())) }`
  - `enum SensorReadError: Error { case noSensors }`; `let plausibleCelsius: ClosedRange<Double> = 1...150`

**Labelling rules** (pinned by tests): rules are looked up in this order: the `models[hw.model]` rules, then the `generic` rules, and the first match wins. In a label, `{n}` becomes the first digit run after the matched prefix plus `numberOffset` (default 0); with no digits, `{n}` and the space before it are dropped. A label is used as a String Catalog key (`Bundle.module.localizedString(forKey:value:table:)`, falling back to the label itself) before `{n}` is substituted. An HID name that no rule matches gets its raw name as the label and `.other`. An SMC key that no rule matches gets the raw key and `.other` **only when the model has no entry**; when it has one, the key is ignored (Open question 1).

**`SensorLabels.json` v1** (`generic`, then `models."Mac16,5"`):

| source | match | pattern | label | category | numberOffset |
|---|---|---|---|---|---|
| hid | prefix | `PMU tdie` | `CPU Die {n}` | cpu | |
| hid | prefix | `PMU tdev` | `SoC Sensor {n}` | soc | |
| hid | exact | `PMU tcal` | — | ignore | |
| hid | exact | `gas gauge battery` | `Battery` | battery | |
| hid | prefix | `NAND CH` | `SSD {n}` | storage | 1 |
| smc | prefix | `TB` | `Battery {n}` | battery | 1 |
| Mac16,5: smc | exact | `TB0T`, `TB1T`, `TB2T` | `Battery 1/2/3` | battery | |

The three Mac16,5 battery keys were checked against the `gas gauge battery` HID value (within 1 °C, observed 34.5–34.9 vs 34.0–34.7). Add GPU and Memory keys only after a load session (Open question 2).

- [ ] **Step 1: Write the failing tests** (`SensorLabelsTests`, a table built in code unless the test says "bundled")

```swift
@Test func bundledTableDecodesWithKnownCategories() throws  // SensorLabeller.bundled(model: "Mac16,5") labels ("hid","PMU tdie3") as ("CPU Die 3", .cpu)
@Test func numberUsesDigitsAfterPrefixPlusOffset()            // "NAND CH0 temp" -> "SSD 1"; "PMU tdie10" -> "CPU Die 10"
@Test func modelRulesWinOverGenericRules()
@Test func ignoredSensorsReturnNil()                          // ("hid","PMU tcal") == nil
@Test func unknownModelListsUnmatchedSMCKeysAsOther()         // model "Mac99,1": ("smc","TCMz") == ("TCMz", .other)
@Test func knownModelIgnoresUnlistedSMCKeys()                 // model "Mac16,5": ("smc","TCMz") == nil
@Test func unmatchedHIDNameKeepsItsNameAsOther()              // ("hid","als-temp") == ("als-temp", .other)
```
`SensorAggregationTests`:
```swift
@Test func duplicateHIDNamesMergeToHottest() {
    // PMU and PMU2 both publish "PMU tdie6"
    let s = makeSensors(hid: [.init(name: "PMU tdie6", celsius: 51.35), .init(name: "PMU tdie6", celsius: 51.45)], smc: [:], labeller: labeller)
    #expect(s.map(\.id) == ["hid:PMU tdie6"]); #expect(s.first?.celsius == 51.45)
}
@Test func implausibleReadingsAreDropped()       // 0, -5, 151, .nan, .infinity dropped; 1 and 150 kept
@Test func sensorsSortByCategoryThenNaturalLabel() // "CPU Die 2" before "CPU Die 10"; cpu before battery before other
@Test func hottestConsidersOnlyCPUGPUSoC()       // battery 60 °C, cpu 50 °C -> cpu sensor; only battery -> nil
@Test func groupsAverageAndSkipHiddenAndOther()  // cpu [50, 54] -> SensorGroup(.cpu, 52, 2); hidden [.battery] omits battery; no .other group
@Test func fanFractionClampsAndRejectsEmptyRange() {
    #expect(fanFraction(FanReading(index: 0, rpm: 3563.5, minimumRPM: 1350, maximumRPM: 5777)) == 0.5)
    #expect(fanFraction(FanReading(index: 0, rpm: 0, minimumRPM: 1350, maximumRPM: 5777)) == 0)   // stopped fan
    #expect(fanFraction(FanReading(index: 0, rpm: 7000, minimumRPM: 1350, maximumRPM: 5777)) == 1)
    #expect(fanFraction(FanReading(index: 0, rpm: 1000, minimumRPM: 2000, maximumRPM: 2000)) == nil)
}
@Test func smcKeysWhileClosedAreOnlyHottestCategories() // includeAll false -> only keys labelled cpu/gpu/soc; true -> every non-ignored key
```
`SystemSensorReaderTests`: `@Test(.tags(.hardware), .enabled(if: !skipHardware)) func readsPlausibleSensorsAndFans()`: `inventory().hasTemperatures`, the snapshot from `read(includeAll: true)` has `!sensors.isEmpty`, every `celsius` is in `plausibleCelsius`, `fans.count == inventory().fanCount`, and `hottestSensor(...) != nil`.

- [ ] **Step 2: Run** `--filter SensorsFeatureTests`. Expected: FAIL (missing types).
- [ ] **Step 3: Implement.** Sorting uses `localizedStandardCompare`. `SystemSensorReader` keeps an `OSAllocatedUnfairLock<State>` holding an optional `SMCConnection` (opened once; if it fails, the reader uses HID only and logs once) and the discovered SMC key names (discovered lazily on the first `read`). `read` throws `SensorReadError.noSensors` when both the sensors and the fans come back empty. `inventory()` returns `hasTemperatures: !HIDSensors.temperatures().isEmpty || smc != nil` and `fanCount: smc.map(SMCFans.count) ?? 0`. A failing `SMCFans.read` gives `[]` fans, not a thrown read. `bundled` decodes `Bundle.module.url(forResource: "SensorLabels", withExtension: "json")`; on failure it logs and uses an empty table, so the fallbacks still apply.
- [ ] **Step 4: Run the tests again.** Expected: PASS.
- [ ] **Step 5: Commit** `git add Packages/GaugeKit/Sources/SensorsFeature Packages/GaugeKit/Tests/SensorsFeatureTests docs/SENSOR_LABELS.md && git commit -m "feat(sensors): label and aggregate SMC and HID sensors"`

#### Task 2.3: Model, preferences and monitor

**Files:**
- Create: `Sources/SensorsFeature/Model/SensorsModel.swift`, `SensorsPreferences.swift`, `SensorsMonitor.swift`, `SensorFormat.swift`
- Test: `Tests/SensorsFeatureTests/SensorsModelTests.swift`, `SensorsPreferencesTests.swift`, `SensorsMonitorTests.swift`, `SensorFormatTests.swift`

**Interfaces:**
- Consumes: Task 2.2 `SensorReading`, `SensorSnapshot`, `hottestSensor`, `fastestFan`, `fanFraction`; Task 0 `SettingsStore.currentTemperatureUnit(in:)`.
- Produces:
  - `@MainActor @Observable public final class SensorsModel { static let failuresUntilUnavailable = 3; public private(set) var sensors: [Sensor]; fans: [FanReading]; hottest: Sensor?; history: RingBuffer<Double> /* hottest °C */; fanHistory: RingBuffer<Double> /* fastest rpm */; status: SampleStatus = .stale; public var includeAll = false; public init(reader: any SensorReading, historyCapacity: Int = 300); public func sample() async; var displayedHottest: Sensor? /* nil when .unavailable */; var displayedFastestFan: FanReading?; var loadState: LoadState /* LoadState(status:hasData: hottest != nil || !fans.isEmpty) */ }`
  - `@MainActor @Observable final class SensorsPreferences { var hiddenGroups: Set<SensorCategory> /* key "sensors.hiddenGroups", [String] */; var showFans: Bool /* key "sensors.showFans", default true */; @ObservationIgnored var onChange: (@MainActor () -> Void)?; init(defaults: UserDefaults = .standard) }`
  - `enum SensorFormat { static func temperatureParts(celsius: Double, unit: TemperatureUnit, locale: Locale = .autoupdatingCurrent) -> (value: String, unit: String); static func rpm(_ rpm: Double, locale: Locale = .autoupdatingCurrent) -> String /* catalog key "%@ rpm"; non-finite -> "—" */ }`
  - `public final class SensorsMonitor: Feature`: `id = "sensors"`, `displayName "Sensors"`, `symbolName = "thermometer.medium"`, `public convenience init(reader: any SensorReading = SystemSensorReader())`, `init(reader:, preferences: SensorsPreferences, temperatureUnit: @escaping @Sendable () -> TemperatureUnit = { SettingsStore.currentTemperatureUnit() })`, `let model`, `let preferences`, `static let temperatureRange: ClosedRange<Double> = 20...105`, `static func temperatureFraction(celsius: Double) -> Double`, `static func temperatureReading(_ model: SensorsModel, unit: TemperatureUnit) -> MenuBarReading`, `static func fansReading(_ model: SensorsModel) -> MenuBarReading`.

**Item values (spec §5.3, native-ui §7.2, §7.4):**

| | Temperature | Fans |
|---|---|---|
| id / symbol / tint | `"temperature"` / `thermometer.medium` / `.orange` | `"fans"` / `fan` / `.cyan` |
| title / caption | "Temperature" / "Temp" | "Fans" / "Fans" |
| summary | "The hottest CPU, GPU or SoC sensor." | "The speed of the fastest fan." |
| defaultEnabled | `true` | `false` |
| widestValueText | `Formatters.temperature(celsius: 105, unit: unit)` | `SensorFormat.rpm(9999)` |
| valueText | `Formatters.temperature(celsius: hottest, unit: unit)` | `SensorFormat.rpm(fastest.rpm)` |
| fraction | `(c − 20) / 85` clamped to 0...1 | `fanFraction(fastest)` |
| history / range | `history` / `20...105` | `fanHistory` / `0...(fans.map(\.maximumRPM).max() ?? 1)` |
| warningRule | `.above`, `60...105`, step 1, default 95, **on** | `.above`, `0.5...1`, step 0.05, default 0.9, off (Open question 3) |
| warningValue / formatThreshold | °C / `Formatters.temperature(celsius: $0, unit: SettingsStore.currentTemperatureUnit())` | fraction / `Formatters.percent` |

The monitor caches `reader.inventory()` on first use. `isAvailable == inventory.hasTemperatures || inventory.fanCount > 0`. `menuBarItems` always contains `temperature`, so the registry test passes on CI VMs, and contains `fans` only when `fanCount > 0`. `start`, `stop`, `detailDidOpen` and `detailDidClose` follow CPU: `includeAll` is on only while the popover is open, and opening it samples at once. There is no baseline, because temperatures are absolute.

- [ ] **Step 1: Write the failing tests**

```swift
// SensorsModelTests (FakeSensorReader scripted like FakeCPUReader, recording includeAll)
@Test func firstSampleProducesValues()            // one .success -> hottest set, history == [52], status == .ok
@Test func failureMarksStaleThenUnavailable()     // ok, fail -> .stale; fail, fail -> .unavailable; displayedHottest == nil
@Test func failureBeforeAnySuccessIsUnavailable()
@Test func recoversAfterFailures()
@Test func outOfOrderSnapshotIsIgnored()          // timestamp <= last -> state unchanged
@Test func historyIsBoundedByCapacity()           // capacity 3, 5 samples -> 3 elements
@Test func includeAllReachesTheReader()           // includeAll = true -> reader.includeAllRequests == [true]
// SensorsPreferencesTests
@Test func defaultsShowEveryGroupAndFans()
@Test func persistsHiddenGroupsAndIgnoresUnknownRawValues() // stored ["cpu","bogus"] -> [.cpu]
@Test func changesCallOnChange()
// SensorFormatTests (Locale(identifier: "en_US"))
@Test func temperaturePartsSplitValueAndUnit() // (52.4,.celsius) == ("52","°C"); (100,.fahrenheit) == ("212","°F")
@Test func rpmFormatsWholeNumbers()           // rpm(1340.28) == "1,340 rpm"; rpm(.nan) == "—"
// SensorsMonitorTests
@Test func contributesTemperatureAndFansItems()   // id "sensors", symbol "thermometer.medium", items ["temperature","fans"] with fanCount 2, styles == MenuBarStyle.allCases, temperature warningRule == WarningRule(comparison: .above, range: 60...105, step: 1, defaultThreshold: 95, defaultEnabled: true)
@Test func fanlessMacHasNoFansItem()              // inventory(fanCount: 0) -> ids == ["temperature"]
@Test func unavailableWithoutAnySensors()         // inventory(false, 0) -> isAvailable false, items still ["temperature"]
@Test func temperatureFractionUsesFixedRange()    // 20 -> 0, 62.5 -> 0.5, 105 -> 1, 10 -> 0, 120 -> 1
@Test func temperatureReadingUsesTheUnit()        // after a 52 °C sample with unit .fahrenheit: valueText == Formatters.temperature(celsius: 52, unit: .fahrenheit), warningValue == 52, historyRange == 20...105
@Test func readingsAreUnavailableBeforeData()     // valueText nil, fraction nil, warningValue nil
@Test func fansReadingIsFastestFan()              // fans [2000 (1350...5777), 4000 (1350...5777)] -> valueText rpm(4000), fraction == fanFraction(fan 2)
@Test func detailVisibilityTogglesIncludeAll()
@Test func startSamplesOnTicksAndStopUnsubscribes() // copy CPUMonitorTests' tick-counter test
```
- [ ] **Step 2: Run** `--filter SensorsFeatureTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the model with CPUModel's off-main `Task.detached(priority: .utility)` read, its status rules and its logging (category `"sensors"`, status changes only). `temperatureParts` converts with `Measurement` and formats with `.number.precision(.fractionLength(0))`; the unit text is `UnitTemperature.symbol`.
- [ ] **Step 4: Run the tests again.** Expected: PASS.
- [ ] **Step 5: Commit** `git add Packages/GaugeKit/Sources/SensorsFeature Packages/GaugeKit/Tests/SensorsFeatureTests && git commit -m "feat(sensors): add the sensors model, preferences and menu bar items"`

#### Task 2.4: Dropdown, settings rows and previews

**Files:**
- Create: `Sources/SensorsFeature/Views/SensorsDetailView.swift`, `SensorsTemperaturesTile.swift`, `SensorsFansTile.swift`, `SensorsSettingsView.swift`, `SensorsDetailPreviews.swift`
- Test: `Tests/SensorsFeatureTests/SensorsDetailViewTests.swift`

**Interfaces:**
- Consumes: `DropdownContainer`, `DropdownHeader(title:context:value:unit:isLoading:)`, `Tile(title:qualifier:)`, `HistoryChart(series:range:stacked:label:format:isAvailable:)`, `LegendRow`/`LegendItem`, `LoadingIndicator`, `GaugeColor.temperature`, `GaugeColor.capacity`, `SettingsPicker`, `dimmedWhenUnavailable(_:)`; Task 2.2–2.3 types.
- Produces: `struct SensorsDetailView: View { enum TileKind { case history, temperatures, fans }; init(model: SensorsModel, preferences: SensorsPreferences, unit: TemperatureUnit); static func visibleTiles(fanCount: Int, showFans: Bool) -> [TileKind]; static func context(hottest: Sensor?) -> String? /* "Hottest: CPU Die 4" */; static func showAllTitle(count: Int) -> String /* "Show all \(count) sensors" */ }`, `struct SensorsSettingsView: View`, and `struct SensorsFansTile` with `static func rangeText(_ fan: FanReading) -> String` (`"\(rpm(min)) – \(rpm(max))"`).

Layout (native-ui §5.1/§5.2): the header is "Sensors" / "Hottest: <label>" / `temperatureParts` value and unit. The graph tile is one orange series, range `20...105`, label "Temperature history", `format` in the user's unit, with a legend of `LegendItem(color: .temperature, label: "Hottest", value:)`. The **Temperatures** tile has one row per `sensorGroups(sensors, hidden: preferences.hiddenGroups)`: the category name, a secondary "avg of N" when N > 1, and the value trailing in monospaced digits. Under the rows, a `DisclosureGroup` titled `showAllTitle(count: sensors.count)` (expansion kept in view `@State`) lists every `Sensor` (label and value). The **Fans** tile has one row per fan ("Fan \(index + 1)", rpm trailing), then a `ProgressView(value: fanFraction ?? 0)` tinted `GaugeColor.capacity` with `rangeText` under it in `.caption`/`.secondary`, dimmed when the fraction is `nil`. While loading, tiles show `LoadingIndicator()`. When unavailable, they show "—" and dim. `SensorsSettingsView` returns bare rows: one `Toggle` per `SensorCategory.groupedCases` (label = `displayName`, bound to "not in `hiddenGroups`"), then a "Show fans" `Toggle`. Previews (normal, unavailable, fanless, many sensors) use a private preview reader.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func tilesAreHistoryTemperaturesThenFans() {
    #expect(SensorsDetailView.visibleTiles(fanCount: 2, showFans: true) == [.history, .temperatures, .fans])
    #expect(SensorsDetailView.visibleTiles(fanCount: 0, showFans: true) == [.history, .temperatures])
    #expect(SensorsDetailView.visibleTiles(fanCount: 2, showFans: false) == [.history, .temperatures])
}
@Test func contextNamesTheHottestSensor() // label "CPU Die 4" -> "Hottest: CPU Die 4"; nil -> nil
@Test func showAllTitleCountsSensors()     // showAllTitle(count: 23) == "Show all 23 sensors"
@Test func fanRangeTextShowsMinAndMax()    // en_US: rangeText(1350...5777) == "1,350 rpm – 5,777 rpm"
@Test func detailViewRendersWithFakeData() // ImageRenderer(content: SensorsDetailView(...)).nsImage != nil for the normal and unavailable models
```
- [ ] **Step 2: Run** `--filter SensorsFeatureTests.SensorsDetailViewTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the views, and add every key to `Localizable.xcstrings`: "Sensors", "Temperature", "Temp", "Fans", "Hottest: %@", "Hottest", "Temperature history", "Temperatures", "avg of %lld", "Show all %lld sensors", "Fan %lld", "%@ rpm", "Show fans", the summaries, the category names, and every label in `SensorLabels.json`. Each file stays under 400 lines and each function under 50.
- [ ] **Step 4: Run** `--filter SensorsFeatureTests`. Expected: all PASS. Then run `scripts/lint.sh`. Expected: no violations.
- [ ] **Step 5: Commit** `git add Packages/GaugeKit/Sources/SensorsFeature Packages/GaugeKit/Tests/SensorsFeatureTests && git commit -m "feat(sensors): add the sensors dropdown and settings rows"`

#### Task 0 inputs from this task (Sensors)

- **Package.swift:**
  ```swift
  .target(name: "SensorsFeature", dependencies: ["GaugeCore", "GaugeUI", "SystemKit"],
          resources: [.process("Resources/Localizable.xcstrings"), .copy("Resources/SensorLabels.json")]),
  .testTarget(name: "SensorsFeatureTests", dependencies: ["SensorsFeature", "GaugeCore", "GaugeUI", "SystemKit"]),
  ```
  Add `"SensorsFeature"` to the `GaugeFeatures` dependencies. SystemKit needs no change, because the new files sit in the existing `SystemKit` and `SystemKitTests` targets. Task 0 also creates stub `Sources/SensorsFeature/` and `Tests/SensorsFeatureTests/` folders with one placeholder file each so the package resolves.
- **Registry:** `import SensorsFeature`, and `SensorsMonitor()` in `makeAll()` after `MemoryMonitor()`, following the spec §2 order: CPU, Memory, Sensors, Network, Disk, Battery.
- **GaugeCore (shared addition):** in `SettingsStore.swift`,
  ```swift
  /// The stored temperature unit, readable from any thread (menu bar threshold formatters are `@Sendable`).
  public nonisolated static func currentTemperatureUnit(in defaults: UserDefaults = .standard) -> TemperatureUnit
  ```
  It reads the same `display.temperatureUnit` key as the instance property, which then calls it. Test: `currentTemperatureUnitMatchesInstanceProperty` in `SettingsStoreTests` (set `.fahrenheit` through the instance, read it back through the static).
- **App: un-hide the temperature unit (M-11).**
  - `App/Gauge/SettingsModel.swift`: add `var temperatureUnit: TemperatureUnit { didSet { settings.temperatureUnit = temperatureUnit; controller.reload() } }`, initialised from `settings.temperatureUnit`. The reload rebuilds the items, so `widestValueText` and the values switch unit. `formatThreshold` reads the unit live, so the Settings slider label follows too.
  - `App/Gauge/GeneralSettingsPane.swift`: replace the comment at lines 29–30 with `SettingsPicker("Temperature unit", selection: $model.temperatureUnit) { Text("Celsius (°C)").tag(TemperatureUnit.celsius); Text("Fahrenheit (°F)").tag(TemperatureUnit.fahrenheit) }`, and add those three keys to `App/Gauge/Localizable.xcstrings`.
  - Docs: `ARCHITECTURE.md` "Settings keys" drops "(its picker is hidden until a feature shows temperatures)" and gains `sensors.hiddenGroups` and `sensors.showFans`. Add a `CHANGELOG.md` `[Unreleased]` line: "Sensors: hottest temperature and fan speed in the menu bar, and a Sensors dropdown."

#### Review Focus (Sensors)

1. **No sensors (CI VM, sandboxed run):** SMC is missing and HID is empty, so the feature is unavailable but still lists the Temperature item for the registry. Pinned by `unavailableWithoutAnySensors` and `failureBeforeAnySuccessIsUnavailable`.
2. **Fanless Mac (MacBook Air):** `FNum` is missing or 0, so there is no Fans item and no Fans tile. Pinned by `fanlessMacHasNoFansItem` and `tilesAreHistoryTemperaturesThenFans`.
3. **Duplicate or dead HID sensors:** PMU and PMU2 publish the same names, and some SMC keys read 0. Pinned by `duplicateHIDNamesMergeToHottest` and `implausibleReadingsAreDropped`.
4. **A Mac model with no JSON entry:** the generic rules still find the hottest value (HID `PMU tdie`), and the SMC keys appear under Other. Pinned by `unknownModelListsUnmatchedSMCKeysAsOther` and `hottestConsidersOnlyCPUGPUSoC`.
5. **A stopped fan or a bad SMC range:** 0 rpm below the minimum, or max ≤ min. Pinned by `fanFractionClampsAndRejectsEmptyRange`.

#### Open questions (Sensors)

1. **Should SMC keys missing from a model's entry be listed under "Other"?** The specs say a generic `T*` → "Other" fallback exists, but not whether it still applies once a model has an entry. On Mac16,5 it would add about 360 opaque keys to "Show all" and cost about 700 SMC calls per tick while the popover is open. **Recommendation:** use the fallback only for models without an entry; a model's entry is authoritative.
2. **GPU and Memory rows on Mac16,5.** No SMC key has yet been verified as GPU or memory without someone loading the GPU and watching keys. HID covers CPU, SoC, battery and SSD. **Recommendation:** ship v1 with what is verified (as in the table above). The maintainer then runs the `docs/SENSOR_LABELS.md` method under GPU load and adds the keys as a JSON-only follow-up. If the GPU row must ship in Plan 2, add a manual step for the user to Task 2.2.
3. **Units for the Fans warning.** Native-ui §7.4 says "slider, above, off" with no value. **Recommendation:** use the fraction of the min–max range (0.5…1, default 90%), so one threshold works across Macs whose fans have different speed ranges; the alternative is an absolute rpm.

---

### Task 3: Network (NetworkFeature / NetworkMonitor)

Network ↓/↑ rates in the menu bar, plus the dropdown from native-ui spec §5.2: a stacked ↓/↑ header; a mirrored history chart scaled to the peak of the last ~10 min with a 1 MB/s floor (§7.2); per-interface rates and local IP; Wi-Fi status; adapters that aren't connected; This Session totals; "Open Network Settings…". Data comes from `getifaddrs` `if_data` (parent spec §5.5). Hardware-port names come from SystemConfiguration and Wi-Fi status from CoreWLAN. All of these are public and local. **This feature makes no network requests of any kind.** The public IP is a seam only (3.2).

Shared rules (all sub-tasks): copy CPUFeature's layout and patterns (`<Name>Reading` protocol plus fake reader, `@MainActor @Observable` model with `status`/`displayed*`/`reset()`/`sample()`, `failuresUntilUnavailable = 3`, `minimumInterval = .milliseconds(250)`, history capacity 300, `@Observable` preferences with `onChange`). Every string goes in `Sources/NetworkFeature/Resources/Localizable.xcstrings` through a `.networkFeature` bundle helper (copy `LocalizedStringResource+Module.swift`). Files stay under 400 lines and functions under 50.

Test commands (private scratch path):
- Feature: `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-network --filter NetworkFeatureTests`
- SystemKit: `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-network --filter 'NetworkInterfacesTests|HardwarePortsTests|WiFiStateTests'`

---

#### Task 3.1: SystemKit/Network readers

**Files:**
- Create: `Packages/GaugeKit/Sources/SystemKit/Network/NetworkInterfaces.swift`, `.../Network/HardwarePorts.swift`, `.../Network/WiFi.swift`
- Test: `Packages/GaugeKit/Tests/SystemKitTests/Network/NetworkInterfacesTests.swift`, `HardwarePortsTests.swift`, `WiFiStateTests.swift`

**Interfaces:**
- Consumes: `SystemKitError.kernel(operation:code:)`.
- Produces:
  - `public struct InterfaceRecord: Sendable, Equatable { name: String; isUp: Bool; isRunning: Bool; isLoopback: Bool; bytesIn: UInt32; bytesOut: UInt32; lastChange: Int64 /* if_data.ifi_lastchange in µs */; ipv4: [String]; ipv6: [String] }` with a memberwise `public init`.
  - `public enum NetworkInterfaces { public static func current() throws -> [InterfaceRecord] }`
  - `public struct HardwarePort: Sendable, Equatable { public enum Kind: Sendable { case wifi, ethernet, other }; bsdName: String; displayName: String; kind: Kind }` plus `public init`.
  - `public enum HardwarePorts { public static func all() -> [HardwarePort]; public static func primaryInterfaceName() -> String? }`
  - `public struct WiFiState: Sendable, Equatable { public enum Band: Sendable { case ghz2_4, ghz5, ghz6 }; interfaceName: String; isPoweredOn: Bool; ssid: String?; rssi: Int?; transmitRateMbps: Double?; channel: Int?; band: Band? }` plus `public init`.
  - `public enum WiFi { public static func current() -> WiFiState?; static func normalizedRSSI(_ raw: Int) -> Int? }`

- [ ] **Step 1: Write the failing tests.** None of them are `.hardware`: getifaddrs and SystemConfiguration work on CI VMs, and a VM's lack of Wi-Fi is a valid answer.

```swift
@Test func loopbackIsListedWithItsIPv4Address() throws {
    let lo = try #require(try NetworkInterfaces.current().first { $0.name == "lo0" })
    #expect(lo.isLoopback && lo.isUp)
    #expect(lo.ipv4.contains("127.0.0.1"))
}
@Test func interfaceNamesAreUnique() throws {
    let names = try NetworkInterfaces.current().map(\.name)
    #expect(Set(names).count == names.count)
}
@Test func ipv6AddressesAreNumeric() throws {   // NI_NUMERICHOST: no DNS lookups
    for record in try NetworkInterfaces.current() { for a in record.ipv6 { #expect(a.contains(":")) } }
}
@Test func portsHaveUniqueNonEmptyNames() {
    let ports = HardwarePorts.all()
    #expect(Set(ports.map(\.bsdName)).count == ports.count)
    #expect(ports.allSatisfy { !$0.bsdName.isEmpty && !$0.displayName.isEmpty })
}
@Test func primaryInterfaceIsNilOrAKnownInterface() throws {
    guard let primary = HardwarePorts.primaryInterfaceName() else { return }
    #expect(try NetworkInterfaces.current().contains { $0.name == primary })
}
@Test func zeroRSSIMeansNotAssociated() {
    #expect(WiFi.normalizedRSSI(0) == nil)
    #expect(WiFi.normalizedRSSI(-52) == -52)
}
@Test func currentWiFiIsNilOrNamed() {
    if let wifi = WiFi.current() { #expect(!wifi.interfaceName.isEmpty) }
}
```

- [ ] **Step 2: Run the SystemKit command.** Expected: FAIL, "cannot find 'NetworkInterfaces' in scope".

- [ ] **Step 3: Implement.**
  - `NetworkInterfaces.current()`: walk `getifaddrs` once and merge entries by `ifa_name`, keeping first-seen order. `AF_LINK` entries supply flags and `ifa_data` cast to `if_data` (`ifi_ibytes`, `ifi_obytes`, `ifi_lastchange`). `AF_INET` and `AF_INET6` entries supply addresses through `getnameinfo(…, NI_NUMERICHOST)`. Always `freeifaddrs`. A non-zero return throws `.kernel(operation: "getifaddrs", code: errno)`. A name with no `AF_LINK` entry gets zero counters.
  - `HardwarePorts.all()`: `SCNetworkInterfaceCopyAll()`. Kind is `.wifi` for `kSCNetworkInterfaceTypeIEEE80211`, `.ethernet` for `kSCNetworkInterfaceTypeEthernet`, and `.other` for everything else (including Bridge and Bluetooth). `displayName` is `SCNetworkInterfaceGetLocalizedDisplayName`. Ports with no BSD name are skipped.
  - `primaryInterfaceName()`: `SCDynamicStoreCopyValue` on `State:/Network/Global/IPv4`, key `PrimaryInterface`, falling back to `State:/Network/Global/IPv6`.
  - `WiFi.current()`: `CWWiFiClient.shared().interface()`, returning `nil` when absent. `ssid()` is `nil` without Location permission on macOS 14+, which is expected (see Open question 1). `rssi` is `normalizedRSSI(rssiValue())`. `transmitRate() > 0` gives `transmitRateMbps`, otherwise nil. Channel and band come from `wlanChannel()`. Nothing in this file prompts for or touches CoreLocation.

- [ ] **Step 4: Run the SystemKit command.** Expected: PASS.

- [ ] **Step 5: Commit.**
```bash
git add Packages/GaugeKit/Sources/SystemKit/Network Packages/GaugeKit/Tests/SystemKitTests/Network
git commit -m "feat(systemkit): read interface counters, hardware ports and Wi-Fi state"
```

---

#### Task 3.2: Reader, rate calculator, model, public-IP seam

**Files:**
- Create: `Sources/NetworkFeature/LocalizedStringResource+Module.swift`, `Sources/NetworkFeature/Resources/Localizable.xcstrings`, `Reader/NetworkReading.swift`, `Reader/NetworkRateCalculator.swift`, `Reader/PublicAddressProviding.swift`, `Model/NetworkModel.swift`, `Model/RateFormat.swift`
- Test: `Tests/NetworkFeatureTests/NetworkRateCalculatorTests.swift`, `NetworkModelTests.swift`, `RateFormatTests.swift`, `Support/FakeNetworkReader.swift`, `Support/Snapshots.swift`

**Interfaces:**
- Consumes: 3.1's `InterfaceRecord`, `HardwarePort`, `WiFiState`, `NetworkInterfaces`, `HardwarePorts`, `WiFi`. Also `RingBuffer`, `SampleStatus`, `LoadState` and `Log` from GaugeCore.
- Produces:
  - `public struct NetworkSnapshot: Sendable, Equatable { interfaces: [InterfaceRecord]; ports: [HardwarePort]; primaryInterface: String?; wifi: WiFiState?; timestamp: ContinuousClock.Instant }`
  - `public protocol NetworkReading: Sendable { func read(includeWiFi: Bool) throws -> NetworkSnapshot }`
  - `public final class SystemNetworkReader: NetworkReading`. It caches `HardwarePorts.all()` in an `OSAllocatedUnfairLock` and refreshes the cache only when an interface name is missing from it, or when `includeWiFi` is true (the dropdown is open). It reads `WiFi.current()` only when `includeWiFi` is true.
  - `public struct InterfaceRate: Sendable, Equatable { name: String; download: Double; upload: Double }` (bytes/s)
  - `public struct NetworkUsage: Sendable, Equatable { interfaces: [InterfaceRate]; download: Double; upload: Double; receivedBytes: UInt64; sentBytes: UInt64 }`
  - `func counterDelta(old: UInt32, new: UInt32, linkChanged: Bool) -> UInt64`
  - `func isCounted(_ name: String, ports: [HardwarePort]) -> Bool`: true when a port with that BSD name has kind `.wifi` or `.ethernet`.
  - `func networkUsage(from old: NetworkSnapshot, to new: NetworkSnapshot) -> NetworkUsage?`: nil when the interval is ≤ 0.
  - `public protocol PublicAddressProviding: Sendable { func publicAddress() async -> String? }` and `public struct NoPublicAddress: PublicAddressProviding` (always nil, makes no request).
  - `enum RateFormat { static func rate(_ bytesPerSecond: Double, locale: Locale = .autoupdatingCurrent) -> String; static func total(_ bytes: UInt64, locale: Locale = .autoupdatingCurrent) -> String }`
  - `NetworkModel` (`@MainActor @Observable public final class`): `usage: NetworkUsage?`, `downloadHistory` and `uploadHistory: RingBuffer<Double>`, `sessionReceived` and `sessionSent: UInt64`, `latest: NetworkSnapshot?`, `status: SampleStatus`, `includeWiFi: Bool`, `publicAddress: String?`, `displayedUsage: NetworkUsage?`, `chartPeak: Double`, `static let chartFloor: Double = 1_000_000`, `init(reader: any NetworkReading, historyCapacity: Int = 300)`, `reset()`, `sample() async`, `refreshPublicAddress(using: any PublicAddressProviding) async`.

- [ ] **Step 1: Write the failing calculator tests.** `Snapshots.swift` gives `snapshot(_ records: [InterfaceRecord], ports: [HardwarePort] = [.en0Wifi], at seconds: Int)` and `record("en0", in:, out:, lastChange: 0)`.

```swift
@Test func ratesAreBytesPerSecondOverTheInterval() {  // en0 in 0→2_000_000, out 0→500_000 over 2 s
    let u = try #require(networkUsage(from: s0, to: s2))
    #expect(u.download == 1_000_000); #expect(u.upload == 250_000)
    #expect(u.receivedBytes == 2_000_000); #expect(u.sentBytes == 500_000)
}
@Test func wrappedCounterCountsAcrossTheWrap() {
    #expect(counterDelta(old: UInt32.max - 99, new: 400, linkChanged: false) == 500)
}
@Test func counterResetAfterLinkChangeCountsFromZero() {
    #expect(counterDelta(old: 1_000_000, new: 3_000, linkChanged: true) == 3_000)
    #expect(counterDelta(old: 1_000, new: 3_000, linkChanged: true) == 2_000)
}
@Test func interfaceThatAppearedIsSkippedUntilItHasABaseline()  // en7 only in new → absent from interfaces, totals = en0 only
@Test func interfaceThatDisappearedIsDropped()                 // en7 only in old → absent, no crash
@Test func vpnLoopbackAndBridgeAreNotCounted()                 // utun3, lo0, bridge0 (kind .other), awdl0 (no port) all carry traffic → u.interfaces.map(\.name) == ["en0"], totals equal en0's
@Test func zeroOrNegativeIntervalYieldsNil()                   // same timestamp → nil; reversed → nil
```

- [ ] **Step 2: Write the failing model and format tests.**

```swift
@Test func firstSampleIsBaselineSecondProducesRates()  // usage nil, history 0 → usage.download == 1_000_000, history.count == 1
@Test func readerFailureMarksStaleThenUnavailable()      // keeps last usage while .stale; after 3 failures displayedUsage == nil
@Test func failureBeforeAnySuccessIsUnavailable()
@Test func outOfOrderOrTooSoonSnapshotIsIgnored()       // 100 ms after previous → usage unchanged
@Test func historyIsBoundedByCapacity()                 // capacity 2, 5 samples → count == 2
@Test func sessionTotalsAccumulateAndSurviveReset() {
    // 3 samples: +2_000_000/+500_000, then +1_000_000/+0
    #expect(model.sessionReceived == 3_000_000); #expect(model.sessionSent == 500_000)
    model.reset(); #expect(model.sessionReceived == 3_000_000)
}
@Test func chartPeakHasOneMegabyteFloor() {
    // idle history [0, 2_000, 500] → chartPeak == 1_000_000
    // history down [4_000_000], up [6_500_000] → chartPeak == 6_500_000
}
@Test func includeWiFiReachesTheReader()                // fake.includeWiFiRequests == [false, true]
@Test func publicAddressComesOnlyFromTheProvider() async {
    await model.refreshPublicAddress(using: NoPublicAddress()); #expect(model.publicAddress == nil)
    await model.refreshPublicAddress(using: FakePublicAddress("203.0.113.7")); #expect(model.publicAddress == "203.0.113.7")
}
@Test func ratesFormatInKilobytesAndUp() {   // locale en_US
    #expect(RateFormat.rate(0, locale: en) == "0 kB/s"); #expect(RateFormat.rate(400, locale: en) == "0 kB/s")
    #expect(RateFormat.rate(12_345, locale: en) == "12 kB/s"); #expect(RateFormat.rate(99_900_000, locale: en) == "99.9 MB/s")
    #expect(RateFormat.rate(1_234_567_890, locale: en) == "1.23 GB/s"); #expect(RateFormat.rate(.nan, locale: en) == "—")
    #expect(RateFormat.total(3_000_000, locale: en) == "3 MB")
}
```

- [ ] **Step 3: Run the feature command.** Expected: FAIL to compile, "cannot find 'networkUsage' in scope".

- [ ] **Step 4: Implement.**
  - `counterDelta`: if `linkChanged && new < old`, return `UInt64(new)` (the counters restarted at link reattach). Otherwise return `UInt64(new &- old)` (wrapping). `networkUsage` passes `linkChanged: old.lastChange != new.lastChange` and walks `new.interfaces` in order, keeping names that are counted (judged by `new.ports`) and present in `old`.
  - `RateFormat.rate`: below 1 000 B/s, format as `Measurement(value: v / 1000, unit: UnitInformationStorage.kilobytes)` with 0 fraction digits and append "/s". Otherwise use `ByteCountFormatStyle(style: .decimal, allowedUnits: .all, …)` plus "/s". A non-finite input returns "—". `total` uses `ByteCountFormatStyle(.decimal)`.
  - Model: copy `CPUModel.record`/`recordFailure` structure. Per success, append `usage.download` and `usage.upload` to the histories, add to the session totals, and set `latest` on every success, including the baseline, so the dropdown can show addresses before the first rate. `reset()` clears only the baseline and failure count. `chartPeak` is `max(chartFloor, downloadHistory.elements.max() ?? 0, uploadHistory.elements.max() ?? 0)`.
  - Seam: `PublicAddressProviding.swift` has a `///` header saying it is the hook for the user's own public-IP solution, that v1 ships `NoPublicAddress`, and that a conforming type must be injected through `NetworkMonitor.init(publicAddress:)`. No other code may make requests.

- [ ] **Step 5: Run the feature command.** Expected: PASS.

- [ ] **Step 6: Commit.** Run `git add` on the 3.2 source and test paths, then `git commit -m "feat(network): rate calculator, model and public-address seam"`.

---

#### Task 3.3: Presentation and dropdown views

**Files:**
- Create: `Sources/NetworkFeature/Model/NetworkPresentation.swift`, `Views/NetworkDetailView.swift`, `Views/NetworkHistoryTile.swift`, `Views/NetworkInterfacesTile.swift`, `Views/NetworkSessionTile.swift`, `Views/NetworkDetailPreviews.swift`
- Test: `Tests/NetworkFeatureTests/NetworkPresentationTests.swift`, `NetworkDetailViewTests.swift`

**Interfaces:**
- Consumes: 3.2's model and types. From GaugeUI: `DropdownContainer`, `DropdownHeader(title:context:values:)` with `StackedValue(symbol: "arrow.down" / "arrow.up", …)`, `Tile(title:qualifier:)`, `MirroredChart(up:down:peak:label:format:isAvailable:)`, `ChartSeries`, `LegendRow`, `LegendItem`, `LoadingIndicator`, `GaugeColor.download` (`.blue`) and `GaugeColor.upload` (`.red`).
- Produces:
  - `struct InterfaceRow: Equatable, Identifiable { enum State: Equatable { case connected(rate: InterfaceRate?, address: String?), notConnected, off }; id: String /* bsdName */; displayName: String; kind: HardwarePort.Kind; state: State; wifiDetail: String? }`
  - `enum NetworkPresentation { static func rows(snapshot: NetworkSnapshot?, usage: NetworkUsage?, showInactive: Bool, showWiFiName: Bool) -> [InterfaceRow]; static func preferredAddress(ipv4: [String], ipv6: [String]) -> String?; static func headerContext(rows: [InterfaceRow], primary: String?, ssid: String?) -> String; static func wifiDetail(_ wifi: WiFiState, showName: Bool) -> String? }`
  - `struct NetworkDetailView: View { let model: NetworkModel; let preferences: NetworkPreferences }`

- [ ] **Step 1: Write the failing tests.**

```swift
@Test func connectedMeansUpRunningWithAnAddress()          // en0 up+running+"192.168.1.20" → .connected; en5 up, not running → .notConnected
@Test func primaryComesFirstThenConnectedThenNotConnected() // ports [en0 wifi, en5 eth, en7 eth], primary "en7" → ids ["en7", "en0", "en5"]
@Test func inactiveAdaptersHiddenWhenOff()                 // showInactive false → no .notConnected rows
@Test func wifiPoweredOffShowsOff()                        // wifi.isPoweredOn false → en0 state == .off
@Test func onlyWiFiAndEthernetPortsAreListed()             // bridge0 (.other), utun3 (no port) absent
@Test func preferredAddressSkipsLinkLocal() {
    #expect(NetworkPresentation.preferredAddress(ipv4: ["192.168.1.20"], ipv6: ["2001:db8::5"]) == "192.168.1.20")
    #expect(NetworkPresentation.preferredAddress(ipv4: [], ipv6: ["fe80::1%en0", "2001:db8::5"]) == "2001:db8::5")
    #expect(NetworkPresentation.preferredAddress(ipv4: [], ipv6: ["fe80::1%en0"]) == nil)
}
@Test func headerContextNamesTheActiveService() {   // en_US
    // primary Wi-Fi, ssid "HomeNet" → "Wi-Fi · HomeNet"; ssid nil → "Wi-Fi"
    // primary Ethernet "USB 10/100/1000 LAN" → "USB 10/100/1000 LAN"; no connected rows → "Not Connected"
}
@Test func wifiDetailHidesTheNameUnlessAllowed() {
    let w = WiFiState(interfaceName: "en0", isPoweredOn: true, ssid: "HomeNet", rssi: -52, transmitRateMbps: 866, channel: 36, band: .ghz5)
    #expect(NetworkPresentation.wifiDetail(w, showName: false) == "−52 dBm · 866 Mbps · Channel 36 (5 GHz)")
    #expect(NetworkPresentation.wifiDetail(w, showName: true) == "HomeNet · −52 dBm · 866 Mbps · Channel 36 (5 GHz)")
    // not associated (rssi nil, channel nil) → "Not Connected"
}
@Test func peakQualifierUsesTheChartPeak()   // NetworkHistoryTile.qualifier(peak: 1_000_000, locale: en) == "Peak 1 MB/s"
```

- [ ] **Step 2: Run the feature command.** Expected: FAIL, "cannot find 'NetworkPresentation' in scope".

- [ ] **Step 3: Implement the presentation statics, then the views.**
  - `NetworkDetailView` mirrors `CPUDetailView`. The header is `DropdownHeader(title: NetworkMonitor.displayName, context: headerContext, values: [↓ download, ↑ upload])` using `RateFormat.rate`, or "—" when `displayedUsage` is nil. It shows three tiles in order:
    - **History**: no title, qualifier `"Peak <rate>"`. `MirroredChart(up: download series, down: upload series, peak: model.chartPeak, label: "Network history", format: RateFormat.rate)` and a `LegendRow` with Download and Upload.
    - **Interfaces**: title "Interfaces". One block per `InterfaceRow`: the display name leading. A connected row has `↓ rate  ↑ rate` trailing in monospaced `.secondary`, then the address line, plus `wifiDetail` for Wi-Fi. A not-connected row reads "Not Connected" and an off row reads "Off", both `.secondary`. A "Public IP" row appears only when `model.publicAddress != nil`.
    - **This Session**: rows "Downloaded" and "Uploaded" with `RateFormat.total`.
  - Use `LoadState(status:hasData:)` for spinners, as CPU does.
  - Previews use a fake reader with Wi-Fi plus Ethernet, one adapter not connected, and the unavailable state.

- [ ] **Step 4: Run the feature command.** Expected: PASS.

- [ ] **Step 5: Commit.** Run `git add` on the 3.3 paths, then `git commit -m "feat(network): dropdown with interfaces, Wi-Fi status and session totals"`.

---

#### Task 3.4: Monitor, menu bar item, preferences, settings, Location opt-in

**Files:**
- Create: `Sources/NetworkFeature/NetworkMonitor.swift`, `NetworkPreferences.swift`, `Reader/LocationAccess.swift`, `Views/NetworkSettingsView.swift`
- Test: `Tests/NetworkFeatureTests/NetworkMonitorTests.swift`, `NetworkPreferencesTests.swift`, `Support/FakeLocationAccess.swift`, `Support/FakePublicAddress.swift`, `SystemNetworkReaderTests.swift`

**Interfaces:**
- Consumes: Everything above. From the shared additions: `MenuBarPair` and `MenuBarReading(pair:)`.
- Produces:
  - `public final class NetworkMonitor: Feature` with: `id: FeatureID = "network"`; `displayName` "Network"; `symbolName = "network"`; `static let networkSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension")!` (a local URL scheme, not a request); `public convenience init(reader: any NetworkReading = SystemNetworkReader(), publicAddress: any PublicAddressProviding = NoPublicAddress())`; `init(reader:preferences:locationAccess:publicAddress:)`; `static func menuBarReading(_ model: NetworkModel) -> MenuBarReading`.
  - `@MainActor @Observable final class NetworkPreferences`: `showWiFiName: Bool` (key `network.showWiFiName`, default **false**), `showInactiveAdapters: Bool` (key `network.showInactiveAdapters`, default **true**), `onChange`, `init(defaults:)`.
  - `@MainActor protocol LocationAccess: AnyObject { var isAuthorized: Bool { get }; func requestAccess() }` and `final class SystemLocationAccess: NSObject, LocationAccess, CLLocationManagerDelegate`.

- [ ] **Step 1: Write the failing tests.**

```swift
@Test func contributesOneNetworkItemInEveryStyleWithNoWarning() {
    let item = try #require(monitor.menuBarItems.only)
    #expect(item.id == "network"); #expect(item.supportedStyles == MenuBarStyle.allCases)
    #expect(item.warningRule == nil); #expect(item.defaultEnabled == false)
    #expect(item.widestValueText == RateFormat.rate(999_400_000))
}
@Test func menuBarReadingPairsDownloadOverUpload() {  // after 2 samples: down 1_000_000, up 250_000
    let r = NetworkMonitor.menuBarReading(model)
    #expect(r.pair?.top.symbol == "arrow.down"); #expect(r.pair?.top.valueText == RateFormat.rate(1_000_000))
    #expect(r.pair?.bottom.symbol == "arrow.up"); #expect(r.pair?.bottom.fraction == 0.25)  // peak = floor 1_000_000
    #expect(r.fraction == 1.0); #expect(r.warningValue == nil)
}
@Test func menuBarReadingIsUnavailableUntilRatesAreKnown()   // r.valueText == nil, r.pair?.top.valueText == nil
@Test func detailVisibilityTogglesWiFiSampling()              // detailDidOpen → model.includeWiFi; close → false
@Test func startSamplesImmediatelyAndStopUnsubscribes()       // copy CPU's waitUntil helper
@Test func wiFiNameOffNeverRequestsLocation() {               // start, detailDidOpen, detailDidClose → fakeLocation.requestCount == 0
}
@Test func turningOnWiFiNameRequestsLocationOnce() {          // preferences.showWiFiName = true → requestCount == 1; off then on while authorized → still 1
}
@Test func openingTheDetailAsksThePublicAddressSeam()         // FakePublicAddress("203.0.113.7") → model.publicAddress == "203.0.113.7" after detailDidOpen
@Test func offersNetworkSettingsMenuItem() {
    #expect(monitor.menuItems.map(\.id) == ["networkSettings"])
    #expect(NetworkMonitor.networkSettingsURL.scheme == "x-apple.systempreferences")
}
@Test func preferencesDefaultAndPersist()                     // fresh suite: showWiFiName false, showInactiveAdapters true; set → new instance reads it
@Test func realReaderListsLoopback() throws {                 // SystemNetworkReader().read(includeWiFi: false).interfaces contains "lo0", wifi == nil
}
```

- [ ] **Step 2: Run the feature command.** Expected: FAIL, "cannot find 'NetworkMonitor' in scope".

- [ ] **Step 3: Implement.**
  - The monitor follows `CPUMonitor`'s lifecycle. `detailDidOpen()` sets `model.includeWiFi = true`, samples now and starts `Task { await model.refreshPublicAddress(using: publicAddress) }`. `detailDidClose()` clears `includeWiFi`.
  - `preferences.onChange` calls `locationAccess.requestAccess()` only when `showWiFiName` changed to true and `!locationAccess.isAuthorized`.
  - Menu bar item: `id: "network"`, caption "Network", summary "Download and upload rates across Wi-Fi and Ethernet.", `tint: .blue`, `defaultEnabled: false` (parent spec §11 suggests CPU, Memory and Sensors), `warningRule: nil` (native-ui §7.4).
  - `menuBarReading`: `valueText` is the download text (nil until there is usage). `fraction` is `max(down, up) / chartPeak`. `history` holds per-sample `max(down, up)` with `historyRange: 0...chartPeak`. The pair halves are ↓ download over ↑ upload, each with its own fraction over `chartPeak`.
  - Menu item `DropdownMenuItem(id: "networkSettings", title: "Open Network Settings…")` calls `NSWorkspace.shared.open(networkSettingsURL)`. If that returns false, it opens System Settings by bundle id `com.apple.systempreferences` and logs an error, as CPU does.
  - `SystemLocationAccess` wraps `CLLocationManager`: `isAuthorized` is `authorizationStatus == .authorizedAlways || .authorized`, and `requestAccess()` calls `requestWhenInUseAuthorization()`. The class is created lazily, so a user who never opts in never instantiates a `CLLocationManager`.
  - `NetworkSettingsView` has two toggles: "Show adapters that aren't connected", and "Show Wi-Fi network name" with a footnote: "macOS asks for Location permission to reveal the Wi-Fi name. Gauge never uses or stores your location."

- [ ] **Step 4: Run the feature command, then check for network APIs.** Expected: the tests PASS, and
`grep -rnE 'URLSession|NWConnection|NWPathMonitor|CFHost|getaddrinfo|CFSocket|URLRequest' Packages/GaugeKit/Sources/NetworkFeature Packages/GaugeKit/Sources/SystemKit/Network` prints nothing.

- [ ] **Step 5: Commit.** Run `git add` on the 3.4 paths, then `git commit -m "feat(network): menu bar item, settings and opt-in Wi-Fi name"`.

---

#### Task 0 inputs from this task (Network)

- **Package.swift:**
  ```swift
  .target(
      name: "NetworkFeature", dependencies: ["GaugeCore", "GaugeUI", "SystemKit"],
      resources: [.process("Resources/Localizable.xcstrings")],
      linkerSettings: [.linkedFramework("CoreLocation")]),
  .testTarget(name: "NetworkFeatureTests", dependencies: ["NetworkFeature", "GaugeCore", "GaugeUI", "SystemKit"]),
  ```
  Add `"NetworkFeature"` to `GaugeFeatures`' dependencies. Add `linkerSettings: [.linkedFramework("SystemConfiguration"), .linkedFramework("CoreWLAN")]` to the `SystemKit` target.
- **Registry:** add `import NetworkFeature` and add `NetworkMonitor()` to `makeAll()` after the Sensors entry (menu bar order CPU, Memory, Sensors, Network, Disk, Battery).
- **App/Info.plist** (integration, not a feature-task file): `NSLocationUsageDescription` = "Gauge uses Location permission only to show the name of your Wi-Fi network. Your location is never used or stored." The app is unsandboxed (`Gauge.entitlements`), so no location entitlement is needed. If sandboxing is turned on later, add `com.apple.security.personal-information.location`.

#### Shared additions (Network)

The menu bar can't show two values today: `MenuBarReading` carries one `valueText`/`fraction`. Native-ui §5.3 asks for Network's stacked ↓/↑ text and two bars. Proposed signature, in `GaugeUI/MenuBar/MenuBarReading.swift`:

```swift
/// Two stacked values for two-way items (network ↓/↑, disk read/write).
public struct MenuBarPair: Sendable, Equatable {
    public struct Half: Sendable, Equatable {
        public var symbol: String            // "arrow.down"
        public var label: LocalizedStringResource  // VoiceOver: "Download"
        public var valueText: String?        // nil → "—"
        public var fraction: Double?         // 0...1 for the Bar style
        public init(symbol: String, label: LocalizedStringResource, valueText: String?, fraction: Double?)
    }
    public var top: Half
    public var bottom: Half
    public init(top: Half, bottom: Half)
}
// MenuBarReading gains `public var pair: MenuBarPair?` (init parameter `pair: MenuBarPair? = nil`, last).
```

`MenuBarLabel` rules when `pair != nil`:
- `.value` and `.labelValue` draw two 9 pt lines, `[symbol] valueText`. Each line has a value slot sized by `widestValueText`, and no item symbol or caption.
- `.bar` draws two `MeterBar`s from `top.fraction` and `bottom.fraction`.
- `.ring` and `.graph` use the reading's own `fraction` and `history`.
- `accessibilityValueText` reads "Download 1.2 MB/s, Upload 80 kB/s", with "No data" for a nil half.

Tests in GaugeUITests:
- `pairedAccessibilityValueReadsBothHalves`
- `pairDoesNotChangeSingleValueItems`: `pair == nil` renders exactly as today.

Disk (read/write) can use the same type. If Task 0 doesn't build this, Network falls back to `valueText` = download only, and the spec's stacked look is lost.

`RateFormat` (sub-kB rates as "0 kB/s" instead of `Formatters.bytesPerSecond`'s "512 bytes/s", which makes the menu bar jump in width) stays local to NetworkFeature. Disk may want to promote it to `Formatters` later.

#### Review Focus

1. **A 32-bit counter wraps on a fast link** (`if_data` wraps every ~34 s at 1 Gb/s). Pinned by `wrappedCounterCountsAcrossTheWrap`.
2. **A USB or Thunderbolt adapter is unplugged or replugged mid-sample.** The interface disappears or appears, and its counters restart at zero, which a naive wrap reading would show as a ~4 GB spike. Pinned by `interfaceThatAppearedIsSkippedUntilItHasABaseline`, `interfaceThatDisappearedIsDropped` and `counterResetAfterLinkChangeCountsFromZero`.
3. **VPN on.** utun traffic also crosses en0, so counting both would double the rates. Pinned by `vpnLoopbackAndBridgeAreNotCounted` and `onlyWiFiAndEthernetPortsAreListed`.
4. **Wi-Fi off, no Wi-Fi at all (a Mac mini on Ethernet, a CI VM), or SSID hidden because there is no Location permission.** Pinned by `wifiPoweredOffShowsOff`, `wifiDetailHidesTheNameUnlessAllowed`, `currentWiFiIsNilOrNamed`, `headerContextNamesTheActiveService` ("Not Connected") and `wiFiNameOffNeverRequestsLocation`.
5. **An idle line looks full, or the scale is stuck high after a burst.** Pinned by `chartPeakHasOneMegabyteFloor` (the floor and the peak over the history window only) and `menuBarReadingPairsDownloadOverUpload` (fractions over the same peak).

#### Open questions

1. **Wi-Fi name and Location permission.** On macOS 14+, CoreWLAN returns `ssid() == nil` unless the app has Location permission, and asking triggers a system prompt. *Recommendation:* never prompt by default. The dropdown shows Wi-Fi status, signal, rate and channel, none of which need the permission. The header reads "Wi-Fi". A "Show Wi-Fi network name" setting (default off) triggers the one-time prompt when switched on, and is the only code path that creates a `CLLocationManager`. This needs `NSLocationUsageDescription` in `App/Info.plist` (Task 0). If the user would rather ship v1 without any location code, delete `LocationAccess` and the toggle; nothing else changes.
2. **32-bit vs 64-bit counters.** The spec fixes `getifaddrs` `if_data`, whose counters are 32-bit. At 10 Gb/s with a 5 s interval they can wrap more than once per interval, which undercounts silently. *Recommendation:* keep `getifaddrs` for v1 as specified, with wrap handling. Swapping `NetworkInterfaces.current()` to `sysctl(NET_RT_IFLIST2)` `if_data64` later is a SystemKit-only change behind the same `InterfaceRecord`.
3. **What "This Session" means.** *Recommendation:* since app launch, counting only while Network is sampling. Totals are kept across `stop`/`start` and sleep, not persisted, and reset on relaunch. The alternative, since boot (raw counters), is meaningless after a counter wrap.
4. **Symbol & Value style for Network.** Native-ui §5.3 says "one symbol + the larger rate, *or* stacked ↑/↓". *Recommendation:* stacked ↓/↑ in both Symbol & Value and Label & Value, using the `MenuBarPair` shared addition. This matches the request for "↓/↑ rates" and keeps the width steady.
5. **Which interfaces count.** *Recommendation:* only hardware Wi-Fi and Ethernet ports, as SystemConfiguration reports them. That includes USB and Thunderbolt Ethernet and iPhone USB tethering. VPN tunnels (utun), Thunderbolt Bridge, AWDL/llw, `ap*`, `anpi*` and loopback are excluded from the rates, totals and interface list. Showing VPN tunnels as their own rows (excluded from totals) would be a small later addition.

---

### Task 4: Disk (DiskFeature / DiskMonitor)

One menu bar item, **Disk**: startup volume used %, off by default (native-ui §7.3, §8). The dropdown follows native-ui §5.2: header `Disk` / "<startup name> · <free> free" / used %; a mirrored read (above, `GaugeColor.diskRead`) / write (below, `GaugeColor.diskWrite`) graph; a **Volumes** tile with name, "used of total", a capacity bar and a kind tag per mounted volume; menu item **Open Disk Utility…** (the app appends Gauge Settings…). Sources (parent §5.5): `URL.resourceValues` for capacity, using `volumeAvailableCapacityForImportantUsage` as Finder does; IOKit `IOBlockStorageDriver` `Statistics` for read/write bytes.

Facts checked on the maintainer's Mac (`ioreg`), which the code relies on:
- Each `IOBlockStorageDriver` has `"Statistics" = {"Bytes (Read)"=…, "Bytes (Write)"=…}` (cumulative `UInt64`).
- Its provider's `"Protocol Characteristics"` has `"Physical Interconnect Location"`: `"Internal"` (NVMe "Apple Fabric", SD reader), `"External"` (USB), `"File"` (every `AppleDiskImageDevice`, whose interconnect is `"Virtual Interface"`).
- Hidden system and simulator-runtime mounts carry `nobrowse` (`MNT_DONTBROWSE`); `/` does not.

Sampling policy (decided here, spec silent): I/O counters every tick; volumes on the first sample, on every tick while the dropdown is open, every 30 s while closed, and at once after `NSWorkspace` mount / unmount / rename notifications. Network volumes are **never** `stat`ed: their capacity comes from `getfsstat(MNT_NOWAIT)`'s cached figures, so a dead SMB server cannot hang a read.

---

#### Task 4.1: SystemKit storage readers

**Files:**
- Create: `Packages/GaugeKit/Sources/SystemKit/Storage/StorageError.swift`, `BlockStorage.swift`, `MountedFileSystems.swift`, `VolumeCapacity.swift`
- Test: `Packages/GaugeKit/Tests/SystemKitTests/Storage/BlockStorageTests.swift`, `MountedFileSystemsTests.swift`, `VolumeCapacityTests.swift`

**Interfaces:**
- Consumes: `IOKit` (already autolinked by `SMCConnection`), `Darwin.getfsstat`, Foundation `URLResourceValues`.
- Produces (all `public`, `Sendable`, `///`-documented):
  - `enum StorageError: Error, Equatable, Sendable { case mountTable(errno: Int32); case capacityUnavailable(mountPoint: String) }`
  - `enum DiskLocation: Sendable, Equatable { case `internal`, external, file, other(String) }` with `init(protocolCharacteristics: [String: Any])` → `nil`-free; missing key → `.other("")`
  - `struct BlockDriveCounters: Sendable, Equatable { let id: UInt64; let bytesRead: UInt64; let bytesWritten: UInt64; let location: DiskLocation }` (`id` = `IORegistryEntryGetRegistryEntryID`)
  - `enum BlockStorage { static func driveCounters() throws -> [BlockDriveCounters]; static func location(forBSDName name: String) -> DiskLocation?; static func byteCounts(statistics: [String: Any]) -> (read: UInt64, written: UInt64)? }`
  - `struct MountedFileSystem: Sendable, Equatable { let mountPoint: String; let device: String; let typeName: String; let isLocal: Bool; let isRoot: Bool; let isBrowsable: Bool; let totalBytes: UInt64; let availableBytes: UInt64 }` with `init(mountPoint:device:typeName:flags: UInt32, blockSize: UInt32, totalBlocks: UInt64, availableBlocks: UInt64)`
  - `enum MountedFileSystems { static func all() throws -> [MountedFileSystem] }`
  - `struct VolumeCapacity: Sendable, Equatable { let name: String; let totalBytes: Int64; let availableBytes: Int64; let isInternal: Bool?; let isRemovable: Bool? }`
  - `enum VolumeCapacityReader { static func read(mountPoint: String) throws -> VolumeCapacity; static func available(important: Int64?, plain: Int?) -> Int64? }`

- [ ] **Step 1: Write the failing tests**

```swift
// BlockStorageTests
@Test func byteCountsReadsTheReadAndWriteKeys() {
    let stats: [String: Any] = ["Bytes (Read)": NSNumber(value: 165_478_400), "Bytes (Write)": NSNumber(value: 42), "Operations (Read)": 1417]
    #expect(BlockStorage.byteCounts(statistics: stats)! == (read: 165_478_400, written: 42))
}
@Test func byteCountsIsNilWhenAKeyIsMissing() { #expect(BlockStorage.byteCounts(statistics: ["Bytes (Read)": 1]) == nil) }
@Test func locationParsesFileAsDiskImageOnly() {
    #expect(DiskLocation(protocolCharacteristics: ["Physical Interconnect": "Virtual Interface", "Physical Interconnect Location": "File"]) == .file)
    // A VM's virtio boot disk may say "Virtual Interface" but is not a disk image.
    #expect(DiskLocation(protocolCharacteristics: ["Physical Interconnect": "Virtual Interface", "Physical Interconnect Location": "Internal"]) == .internal)
    #expect(DiskLocation(protocolCharacteristics: ["Physical Interconnect Location": "External"]) == .external)
    #expect(DiskLocation(protocolCharacteristics: [:]) == .other(""))
}
@Test(.tags(.hardware), .enabled(if: !skipHardware)) func driveCountersFindsAnInternalDrive() throws {
    #expect(try BlockStorage.driveCounters().contains { $0.location == .internal })
}
// MountedFileSystemsTests
@Test func mountedFileSystemDecodesFlagsAndBytes() {
    let fs = MountedFileSystem(mountPoint: "/", device: "/dev/disk3s1s1", typeName: "apfs",
        flags: 0x1000 | 0x4000, blockSize: 4096, totalBlocks: 1000, availableBlocks: 250)
    #expect(fs.isLocal && fs.isRoot && fs.isBrowsable)
    #expect(fs.totalBytes == 4_096_000 && fs.availableBytes == 1_024_000)
    let hidden = MountedFileSystem(mountPoint: "/System/Volumes/VM", device: "/dev/disk3s6", typeName: "apfs",
        flags: 0x1000 | 0x100000, blockSize: 4096, totalBlocks: 1, availableBlocks: 1)
    #expect(!hidden.isBrowsable)
}
@Test func byteArithmeticSaturatesInsteadOfOverflowing() {
    let fs = MountedFileSystem(mountPoint: "/x", device: "", typeName: "smbfs", flags: 0, blockSize: .max, totalBlocks: .max, availableBlocks: .max)
    #expect(fs.totalBytes == .max && !fs.isLocal)
}
@Test func allIncludesTheRootFileSystem() throws {   // getfsstat works on CI VMs: untagged
    let root = try #require(try MountedFileSystems.all().first(where: \.isRoot))
    #expect(root.mountPoint == "/" && root.isLocal && root.totalBytes > 0)
}
// VolumeCapacityTests
@Test func availableUsesImportantUsageThenFallsBack() {
    #expect(VolumeCapacityReader.available(important: 100, plain: 7) == 100)
    #expect(VolumeCapacityReader.available(important: nil, plain: 7) == 7)
    #expect(VolumeCapacityReader.available(important: 0, plain: 7) == 7)
    #expect(VolumeCapacityReader.available(important: nil, plain: nil) == nil)
}
@Test func readsTheStartupVolume() throws {
    let c = try VolumeCapacityReader.read(mountPoint: "/")
    #expect(!c.name.isEmpty && c.totalBytes > 0 && (0...c.totalBytes).contains(c.availableBytes))
}
@Test func missingMountPointThrows() {
    #expect(throws: StorageError.capacityUnavailable(mountPoint: "/Volumes/gauge-missing")) {
        try VolumeCapacityReader.read(mountPoint: "/Volumes/gauge-missing") }
}
```

- [ ] **Step 2: Run to verify they fail**
Run: `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-disk --filter 'SystemKitTests\.(BlockStorage|MountedFileSystems|VolumeCapacity)'`
Expected: build FAIL, "cannot find 'BlockStorage' in scope".

- [ ] **Step 3: Implement**
  - `BlockStorage.driveCounters()`: `IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator)`; non-success → `SystemKitError.kernel(operation: "IOServiceGetMatchingServices", code:)`. Per entry: `"Statistics"` via `IORegistryEntryCreateCFProperty` → `byteCounts`, skip the entry when `nil`; location via `IORegistryEntrySearchCFProperty(entry, kIOServicePlane, "Protocol Characteristics", nil, IOOptionBits(kIORegistryIterateParents | kIORegistryIterateRecursively))`. Release every `io_object_t`.
  - `location(forBSDName:)`: `IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, name))`, then the same parent search; `nil` when no service.
  - `MountedFileSystems.all()`: `getfsstat(nil, 0, MNT_NOWAIT)` for the count, then into a `[statfs]` buffer with `MNT_NOWAIT` (never waits on a network server); `-1` → `StorageError.mountTable(errno:)`. C-string tuples read with `withUnsafeBytes`. Flags: `MNT_LOCAL`, `MNT_ROOTFS`, `MNT_DONTBROWSE`; byte products use `multipliedReportingOverflow`, saturating to `.max`.
  - `VolumeCapacityReader.read`: one `URL(fileURLWithPath:isDirectory: true).resourceValues(forKeys:)` call for `.volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey, .volumeIsInternalKey, .volumeIsRemovableKey`; any thrown error or a missing total → `.capacityUnavailable(mountPoint:)`; available clamped to `0...total`.

- [ ] **Step 4: Run to verify they pass** (same command). Expected: PASS.
- [ ] **Step 5: Commit**
```bash
git add Packages/GaugeKit/Sources/SystemKit/Storage Packages/GaugeKit/Tests/SystemKitTests/Storage
git commit -m "feat(systemkit): read block storage counters, mount table and volume capacity"
```

---

#### Task 4.2: Disk reader, rate calculator and volume list

**Files:**
- Create: `Sources/DiskFeature/LocalizedStringResource+Module.swift` (`.diskFeature`, copy of CPU's), `Sources/DiskFeature/Resources/Localizable.xcstrings`, `Sources/DiskFeature/Reader/DiskReading.swift`, `Reader/DiskActivityCalculator.swift`, `Reader/VolumeList.swift`
- Test: `Tests/DiskFeatureTests/DiskActivityCalculatorTests.swift`, `VolumeListTests.swift`, `SystemDiskReaderTests.swift`, `Support/FakeDiskReader.swift`, `Support/Hardware.swift` (copy of SystemKitTests')

(Paths relative to `Packages/GaugeKit/`.)

**Interfaces:**
- Consumes: Task 4.1's types.
- Produces:
  - `struct DiskActivitySnapshot: Sendable, Equatable { let drives: [BlockDriveCounters]; let timestamp: ContinuousClock.Instant }`
  - `enum VolumeKind: Sendable, Equatable, CaseIterable { case `internal`, external, diskImage, network }`
  - `struct Volume: Sendable, Equatable, Identifiable { let id: String /* mount point */; let name: String; let kind: VolumeKind; let isStartup: Bool; let totalBytes: Int64; let availableBytes: Int64; var usedBytes: Int64 { get }; var usedFraction: Double? { get } /* nil when total ≤ 0 */ }`
  - `struct VolumesSnapshot: Sendable, Equatable { let volumes: [Volume]; let timestamp: ContinuousClock.Instant }`
  - `protocol DiskReading: Sendable { func readActivity() throws -> DiskActivitySnapshot; func readVolumes() throws -> VolumesSnapshot }`
  - `struct SystemDiskReader: DiskReading` with `public init()` and internal `init(mounts: @escaping @Sendable () throws -> [MountedFileSystem], capacity: @escaping @Sendable (String) throws -> VolumeCapacity, location: @escaping @Sendable (String) -> DiskLocation?, drives: @escaping @Sendable () throws -> [BlockDriveCounters])`
  - `struct DiskRates: Sendable, Equatable { let readBytesPerSecond: Double; let writeBytesPerSecond: Double }`
  - `func diskRates(from: DiskActivitySnapshot, to: DiskActivitySnapshot) -> DiskRates?`
  - `enum VolumeList { static func isListed(_ fs: MountedFileSystem) -> Bool; static func kind(isLocal: Bool, location: DiskLocation?, isInternal: Bool?, isRemovable: Bool?) -> VolumeKind; static func sorted(_ volumes: [Volume]) -> [Volume]; static func bsdName(fromDevice: String) -> String? }`

- [ ] **Step 1: Write the failing tests** (helpers `drive(id:read:written:location:)` and `activity(_:at:)` in `FakeDiskReader.swift`, with a fixed origin as CPU's `snapshot(at:)`)

```swift
@Test func ratesAreBytesPerSecondSummedOverDrives() {
    let r = diskRates(from: activity([drive(1, read: 0, written: 0), drive(2, read: 0, written: 0)], at: 0),
                      to: activity([drive(1, read: 4_000_000, written: 1_000_000), drive(2, read: 2_000_000, written: 0)], at: 2))
    #expect(r == DiskRates(readBytesPerSecond: 3_000_000, writeBytesPerSecond: 500_000))
}
@Test func diskImageDrivesAreExcludedFromRates() // drive(3, …, location: .file) grows by 9 MB → rates 0
@Test func driveThatAppearsOrDisappearsContributesNothing() // id 1 only in `from`, id 2 only in `to` → (0, 0)
@Test func counterGoingBackwardsCountsAsZero() // read 10_000 → 5_000 → readBytesPerSecond == 0
@Test func zeroOrNegativeElapsedTimeGivesNil() // same instant → nil; `to` earlier → nil
@Test func hiddenMountsAreNotListed() {
    #expect(!VolumeList.isListed(fs("/System/Volumes/Data", browsable: false)))
    #expect(!VolumeList.isListed(fs("/dev", type: "devfs")))
    #expect(!VolumeList.isListed(fs("/System/Volumes/Data/home", type: "autofs", browsable: false)))
    #expect(VolumeList.isListed(fs("/", root: true)) && VolumeList.isListed(fs("/Volumes/Backup")))
}
@Test func kindClassifiesEveryVolume() {
    #expect(VolumeList.kind(isLocal: false, location: nil, isInternal: nil, isRemovable: nil) == .network)
    #expect(VolumeList.kind(isLocal: true, location: .file, isInternal: false, isRemovable: true) == .diskImage)
    #expect(VolumeList.kind(isLocal: true, location: .external, isInternal: false, isRemovable: false) == .external)
    #expect(VolumeList.kind(isLocal: true, location: .internal, isInternal: true, isRemovable: true) == .external) // SD card
    #expect(VolumeList.kind(isLocal: true, location: .internal, isInternal: true, isRemovable: false) == .internal)
    #expect(VolumeList.kind(isLocal: true, location: nil, isInternal: nil, isRemovable: nil) == .internal)
}
@Test func sortedPutsStartupFirstThenKindThenName() // [net "Share", ext "b", int "Macintosh HD" (startup), ext "A", dmg "Xcode"]
    // → ["Macintosh HD", "A", "b", "Xcode", "Share"] (kind order internal, external, diskImage, network; localizedStandardCompare)
@Test func bsdNameStripsTheDevicePrefix() { #expect(VolumeList.bsdName(fromDevice: "/dev/disk3s1s1") == "disk3s1s1"); #expect(VolumeList.bsdName(fromDevice: "//guest@nas/share") == nil) }
@Test func usedFractionIsNilForAZeroTotal() // Volume(totalBytes: 0, availableBytes: 0).usedFraction == nil; 494 GB / 124 GB free → used 370 GB, ≈0.749
// SystemDiskReaderTests (fake closures)
@Test func readVolumesSkipsAVolumeThatFailsButKeepsTheRest() // capacity throws for "/Volumes/USB" → result ids == ["/"]
@Test func rootCapacityFailureFailsTheRead() // capacity throws for "/" → readVolumes() throws
@Test func networkVolumeNeverQueriesCapacityOrIOKit() {
    // mounts: "/" and smbfs "/Volumes/Share" (not local, 1000 blocks of 4096, 400 available)
    // → capacity and location closures were called only with "/" / its BSD name;
    // Share has kind .network, name "Share", totalBytes 4_096_000, availableBytes 1_638_400
}
@Test func realReaderFindsOneStartupVolume() throws { // untagged: works on CI VMs
    let v = try SystemDiskReader().readVolumes().volumes
    #expect(v.filter(\.isStartup).count == 1 && v.first?.isStartup == true)
}
@Test(.tags(.hardware), .enabled(if: !skipHardware)) func realReaderReadsActivity() throws {
    #expect(try !SystemDiskReader().readActivity().drives.isEmpty)
}
```

- [ ] **Step 2: Run to verify they fail**
Run: `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-disk --filter DiskFeatureTests`
Expected: build FAIL, "cannot find 'diskRates' in scope".

- [ ] **Step 3: Implement**
  - `diskRates`: elapsed = `to.timestamp - from.timestamp`, `nil` unless `> .zero`; match drives by `id`; skip `location == .file` (a disk image's I/O is already counted on the drive holding the image); per-drive delta `new >= old ? new - old : 0`; divide by elapsed seconds.
  - `isListed`: `fs.isRoot || (fs.isBrowsable && !["devfs", "autofs"].contains(fs.typeName))`.
  - `SystemDiskReader.readVolumes()`: `mounts()` filtered by `isListed`; local → `capacity(mountPoint)` (skip that volume on error unless it is the root, then rethrow) and `location(bsdName)`; network → statfs figures, name = last path component of the mount point; `VolumeList.sorted`. Default closures are `MountedFileSystems.all`, `VolumeCapacityReader.read`, `BlockStorage.location(forBSDName:)`, `BlockStorage.driveCounters`.
  - Catalog: add the keys used in 4.2–4.4 (listed in 4.4 Step 3).

- [ ] **Step 4: Run to verify they pass** (same command). Expected: PASS.
- [ ] **Step 5: Commit**
```bash
git add Packages/GaugeKit/Sources/DiskFeature Packages/GaugeKit/Tests/DiskFeatureTests
git commit -m "feat(disk): add disk reader, rate calculator and volume list"
```

---

#### Task 4.3: DiskModel

**Files:**
- Create: `Sources/DiskFeature/Model/DiskModel.swift`, `Sources/DiskFeature/Model/FailureCounter.swift`
- Test: `Tests/DiskFeatureTests/DiskModelTests.swift`, `FailureCounterTests.swift`

**Interfaces:**
- Consumes: 4.2's `DiskReading`, `DiskRates`, `Volume`, `diskRates(from:to:)`; `RingBuffer`, `SampleStatus`, `LoadState`, `Log`.
- Produces:
  - `struct FailureCounter { static let failuresUntilUnavailable = 3; mutating func success() -> SampleStatus /* .ok */; mutating func failure(hasValue: Bool) -> SampleStatus }`
  - `@MainActor @Observable final class DiskModel` with `init(reader: any DiskReading, historyCapacity: Int = 300, now: @escaping @Sendable () -> ContinuousClock.Instant = { .now })`; `static let minimumInterval: Duration = .milliseconds(250)`; `static let volumeRefreshInterval: Duration = .seconds(30)`; `private(set) var rates: DiskRates?`; `private(set) var rateHistory: RingBuffer<DiskRates>`; `private(set) var volumes: [Volume]`; `private(set) var usedHistory: RingBuffer<Double>`; `private(set) var activityStatus: SampleStatus` and `volumesStatus: SampleStatus` (both start `.stale`); `var refreshesVolumesEveryTick: Bool`; `var displayedRates: DiskRates?`; `var displayedStartupVolume: Volume?`; `var activityLoadState: LoadState`; `var volumesLoadState: LoadState`; `func reset()`; `func invalidateVolumes()`; `func sample() async`; `static func volumesAreDue(lastRead: ContinuousClock.Instant?, now: ContinuousClock.Instant, everyTick: Bool, invalidated: Bool) -> Bool`.

- [ ] **Step 1: Write the failing tests** (`FakeDiskReader` scripts activity and volume results separately and logs `activityReadCount` / `volumesReadCount`; a `TestClock` lock-protected `Instant` drives `now`)

```swift
@Test func firstActivitySampleIsBaselineSecondProducesRates() // rates nil after 1st; (3 MB/s, 0.5 MB/s) after 2nd; rateHistory.count == 1
@Test func volumesAreReadOnTheFirstSampleThenEvery30Seconds() {
    // samples at t=0, 2 s, 31 s → volumesReadCount == 2
}
@Test func volumesAreDueRules() {
    #expect(DiskModel.volumesAreDue(lastRead: nil, now: t0, everyTick: false, invalidated: false))
    #expect(!DiskModel.volumesAreDue(lastRead: t0, now: t0 + .seconds(29), everyTick: false, invalidated: false))
    #expect(DiskModel.volumesAreDue(lastRead: t0, now: t0 + .seconds(30), everyTick: false, invalidated: false))
    #expect(DiskModel.volumesAreDue(lastRead: t0, now: t0 + .seconds(1), everyTick: true, invalidated: false))
    #expect(DiskModel.volumesAreDue(lastRead: t0, now: t0 + .seconds(1), everyTick: false, invalidated: true))
}
@Test func invalidateVolumesReadsThemOnTheNextSample() // after invalidateVolumes(), next sample at +2 s reads volumes
@Test func activityFailureMarksStaleThenUnavailableWhileVolumesStayOK() // 3 activity failures → activityStatus .unavailable, volumesStatus .ok
@Test func volumeFailureKeepsTheLastVolumesAsStale() // ok then 1 failure → volumes unchanged, .stale; 3 → .unavailable, displayedStartupVolume nil
@Test func failureBeforeAnySuccessIsUnavailable() // both statuses .unavailable
@Test func outOfOrderVolumesSnapshotIsIgnored() // snapshot timestamped before the current one → volumes unchanged
@Test func activityCloserThanMinimumIntervalIsIgnored() // second read 100 ms after the first → rates still nil
@Test func usedHistoryFollowsTheStartupVolume() // startup 75% used, 2 samples → usedHistory.elements == [0.75, 0.75]
@Test func resetMakesTheNextActivitySampleABaselineAndRereadsVolumes()
@Test func loadStatesDistinguishLoadingFromUnavailable() // before data .loading; after failure-first .unavailable; with data .ready
// FailureCounterTests
@Test func failureCounterFollowsTheModelRule() // failure(hasValue: false) → .unavailable; with value: .stale, .stale, .unavailable; success() → .ok and resets
```

- [ ] **Step 2: Run to verify they fail**
Run: `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-disk --filter DiskFeatureTests.DiskModel`
Expected: build FAIL, "cannot find 'DiskModel' in scope".

- [ ] **Step 3: Implement** as `CPUModel`: each read in its own `Task.detached(priority: .utility) { Result { … } }`, the two run with `async let` so a slow volume read never delays the rates. Volume reads use `now()` for due-ness; the snapshot's own timestamp orders results. Log status changes only (`Log.logger(category: "disk")`). `usedHistory` appends the startup `usedFraction` after each sample that has one.

- [ ] **Step 4: Run to verify they pass.** Expected: PASS.
- [ ] **Step 5: Commit**
```bash
git add Packages/GaugeKit/Sources/DiskFeature/Model Packages/GaugeKit/Tests/DiskFeatureTests
git commit -m "feat(disk): add disk model with separate activity and volume status"
```

---

#### Task 4.4: Dropdown views and DiskMonitor

**Files:**
- Create: `Sources/DiskFeature/DiskMonitor.swift`, `Views/DiskDetailView.swift`, `Views/DiskActivityTile.swift`, `Views/DiskVolumesTile.swift`, `Views/DiskDetailPreviews.swift`
- Test: `Tests/DiskFeatureTests/DiskDetailViewTests.swift`, `DiskMonitorTests.swift`

**Interfaces:**
- Consumes: 4.3's `DiskModel`; GaugeUI `DropdownContainer`, `DropdownHeader`, `Tile`, `MirroredChart`, `ChartSeries`, `LegendRow`/`LegendItem`, `LoadingIndicator`, `GaugeColor.diskRead/.diskWrite/.capacity`, `dimmedWhenUnavailable`, `MenuBarItem`, `MenuBarReading`, `DropdownMenuItem`, `WarningRule`; GaugeCore `Formatters.percent`, `Formatters.bytesPerSecond`, **`Formatters.bytes`** (Task 0).
- Produces: `public final class DiskMonitor: Feature` — `id = "disk"`, `displayName = "Disk"`, `symbolName = "internaldrive"`, `public convenience init(reader: any DiskReading = SystemDiskReader())`, internal `init(reader:notificationCenter: NotificationCenter)` (default `NSWorkspace.shared.notificationCenter`); `static let diskUtilityBundleID = "com.apple.DiskUtility"`; `static func menuBarReading(_ model: DiskModel) -> MenuBarReading`; `settingsView` → `nil`. View helpers: `DiskDetailView.context(for: Volume?) -> String?`, `DiskActivityTile.peak(_ history: [DiskRates]) -> Double`, `DiskVolumesTile.usageText(_ v: Volume) -> String`, `DiskVolumesTile.tag(for: VolumeKind) -> LocalizedStringResource?`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func contributesOneDiskItemOffByDefault() throws {
    let m = DiskMonitor(reader: FakeDiskReader())
    #expect(DiskMonitor.id == "disk" && DiskMonitor.symbolName == "internaldrive")
    #expect(String(localized: DiskMonitor.displayName) == "Disk")
    let item = try #require(m.menuBarItems.first)
    #expect(m.menuBarItems.map(\.id) == ["disk"] && item.defaultEnabled == false)
    #expect(item.supportedStyles == MenuBarStyle.allCases && item.widestValueText == Formatters.percent(1))
    #expect(item.warningRule == WarningRule(comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: false))
    #expect(String(localized: item.summary) == "How full the startup disk is.")
    #expect(m.settingsView == nil)
}
@Test func menuBarReadingShowsStartupUsedPercent() async {
    // before sampling: MenuBarReading(valueText: nil, fraction: nil, history: [], warningValue: nil)
    // after one sample with startup 75% used: valueText Formatters.percent(0.75), fraction 0.75, history [0.75], warningValue 0.75
}
@Test func menuItemsOfferDiskUtility() // menuItems.map(\.id) == ["diskUtility"], title "Open Disk Utility…"
@Test func detailOpenRefreshesVolumesEveryTickAndSamplesAtOnce() // detailDidOpen → model.refreshesVolumesEveryTick, volumesReadCount +1 (waitUntil); detailDidClose → false
@Test func mountNotificationRereadsVolumes() {
    // private NotificationCenter; start(sampler:) with a 10 s interval; post NSWorkspace.didMountNotification
    // → waitUntil volumesReadCount increases; same for didUnmountNotification and didRenameVolumeNotification
}
@Test func stopRemovesMountObserversAndUnsubscribes() // after stop(), posting didMount does not read; no further ticks read
@Test func startSamplesOnTicksFromAFreshBaseline() // copy CPUMonitorTests.startSamplesOnTicksAndStopUnsubscribes
// DiskDetailViewTests
@Test func contextNamesTheStartupVolumeAndFreeSpace() // Volume "Macintosh HD", 124 GB free → "Macintosh HD · \(Formatters.bytes(124_000_000_000)) free"; nil → nil
@Test func usageTextIsUsedOfTotal() // 370 GB of 494 GB → "\(Formatters.bytes(370_000_000_000)) of \(Formatters.bytes(494_000_000_000))"; total 0 → "—"
@Test func tagNamesEveryNonInternalKind() // .internal → nil; .external "External"; .diskImage "Disk Image"; .network "Network"
@Test func peakHasAOneMegabytePerSecondFloor() { #expect(DiskActivityTile.peak([]) == 1_000_000); #expect(DiskActivityTile.peak([DiskRates(readBytesPerSecond: 5e6, writeBytesPerSecond: 8e6)]) == 8e6) }
```

- [ ] **Step 2: Run to verify they fail**
Run: `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-disk --filter DiskFeatureTests`
Expected: build FAIL, "cannot find 'DiskMonitor' in scope".

- [ ] **Step 3: Implement**
  - `DiskMonitor`: copy `CPUMonitor`'s lifecycle. `start(sampler:)`: `model.reset()`, subscribe, add observers (queue `.main`, `MainActor.assumeIsolated { model.invalidateVolumes(); sampleNow() }`) for `NSWorkspace.didMountNotification`, `.didUnmountNotification`, `.didRenameVolumeNotification`, removing old ones first so a second `start` never stacks; `stop()` cancels the subscription and removes the observers. `detailDidOpen()` sets `refreshesVolumesEveryTick = true`, `invalidateVolumes()`, samples now; `detailDidClose()` sets it false. Menu bar item: `title`/`caption` "Disk", `tint: .gray`, `defaultEnabled: false`, warning rule as tested, `formatThreshold: { Formatters.percent($0) }`, `historyRange: 0...1`. `openDiskUtility()` copies `openActivityMonitor()` with `diskUtilityBundleID`. `isAvailable` → `true`.
  - `DiskDetailView`: `DropdownHeader(title: DiskMonitor.displayName, context: Self.context(for: startup), value: startup?.usedFraction.map { Formatters.percent($0) }, unit: nil, isLoading: model.volumesLoadState == .loading)`; tiles: `DiskActivityTile`, `DiskVolumesTile`.
  - `DiskActivityTile`: `Tile(title: nil)` with `MirroredChart(up: read series (GaugeColor.diskRead, "Read"), down: write series (GaugeColor.diskWrite, "Write"), peak: Self.peak(model.rateHistory.elements), label: "Disk activity", format: { Formatters.bytesPerSecond($0) }, isAvailable: model.displayedRates != nil)` and `LegendRow([Read, Write])` with `Formatters.bytesPerSecond` values, `""` while loading, "—" when unavailable (CPU's `percent` rule). `peak` = max of both series, floor `1_000_000` (`static let peakFloor: Double = 1_000_000`).
  - `DiskVolumesTile`: `Tile(title: "Volumes")`; `LoadingIndicator()` while `.loading`; per volume a row: name (`.lineLimit(1)`, truncating middle) + tag (`.caption`, `.secondary`) leading, `usageText` trailing (`.monospacedDigit()`, `.secondary`), then `ProgressView(value: usedFraction ?? 0).progressViewStyle(.linear).tint(GaugeColor.capacity)` dimmed via `dimmedWhenUnavailable(usedFraction != nil)`. Row is one accessibility element: label "<name>, <tag>", value "<usage> used".
  - Catalog keys: "Disk", "How full the startup disk is.", "Open Disk Utility…", "Read", "Write", "Disk activity", "Volumes", "External", "Disk Image", "Network", "%@ of %@", "%@ · %@ free", "%@ used".
  - Previews: normal (startup + USB + dmg + SMB), unavailable, many volumes on a small screen; a preview reader in `DiskDetailPreviews.swift`.

- [ ] **Step 4: Run to verify they pass** (same command). Expected: PASS, then `scripts/lint.sh` clean for the DiskFeature paths.
- [ ] **Step 5: Commit**
```bash
git add Packages/GaugeKit/Sources/DiskFeature Packages/GaugeKit/Tests/DiskFeatureTests
git commit -m "feat(disk): add disk dropdown and menu bar item"
```

---

#### Task 0 inputs from this task (Disk)

- `Package.swift`:
  ```swift
  .target(name: "DiskFeature", dependencies: ["GaugeCore", "GaugeUI", "SystemKit"],
          resources: [.process("Resources/Localizable.xcstrings")]),
  .testTarget(name: "DiskFeatureTests", dependencies: ["DiskFeature", "GaugeCore", "GaugeUI", "SystemKit"]),
  ```
  and add `"DiskFeature"` to `GaugeFeatures`' dependencies. SystemKit needs no change: `Storage/` is picked up automatically and IOKit is already autolinked.
- Registry: `import DiskFeature`; `DiskMonitor()` in `makeAll()` after the Network feature and before Battery (the §5.4 sidebar order).
- Shared GaugeCore addition, in `Formatters`, with a test in `GaugeCoreTests`:
  ```swift
  /// Formats a byte count with Finder's units (decimal); negative input is treated as zero.
  public static func bytes(_ value: Int64, locale: Locale = .autoupdatingCurrent) -> String
  // ByteCountFormatStyle(style: .file, allowedUnits: .all, spellsOutZero: false, includesActualByteCount: false, locale:)
  // test: Formatters.bytes(494_000_000_000, locale: en_US) == "494 GB"; bytes(-1) == bytes(0)
  ```
  (Memory may ask for a binary `.memory` variant. If it does, use one function with a `style:` parameter.)
- `CHANGELOG.md` `[Unreleased]`: "Disk menu bar item and dropdown (off by default)."

#### Review Focus

1. **A drive is ejected or a volume unmounts mid-sample.** Its counters vanish and its capacity read throws. Pinned by `driveThatAppearsOrDisappearsContributesNothing`, `readVolumesSkipsAVolumeThatFailsButKeepsTheRest` and `mountNotificationRereadsVolumes`.
2. **A network share whose server has gone away.** It must never block a read. Pinned by `networkVolumeNeverQueriesCapacityOrIOKit`; a zero cached total shows "—" (`usedFractionIsNilForAZeroTotal`, `usageTextIsUsedOfTotal`).
3. **Disk images, including the hidden Xcode simulator runtimes.** They must not be listed when `nobrowse`, must be tagged when visible, and must not double-count I/O. Pinned by `hiddenMountsAreNotListed`, `kindClassifiesEveryVolume` and `diskImageDrivesAreExcludedFromRates`.
4. **A CI or VM boot disk on a virtual interconnect.** It is classified by location `"File"` and not by `"Virtual Interface"`, so its I/O still counts. Pinned by `locationParsesFileAsDiskImageOnly`.
5. **The startup volume can't be read, or a counter resets.** The menu bar must show "—" rather than a stale or huge number. Pinned by `rootCapacityFailureFailsTheRead`, `volumeFailureKeepsTheLastVolumesAsStale` and `counterGoingBackwardsCountsAsZero`.

#### Open questions

1. **Tags for disk images and network volumes.** §5.2 names only an "external" tag. Without more tags, a mounted `.dmg` or SMB share looks like an internal disk. *Recommendation:* also tag "Disk Image" and "Network" (one `tag(for:)` function; `.internal` stays untagged).
2. **Disk-image I/O in the read/write graph.** Reads from a mounted `.dmg` also appear as reads of the physical drive that holds the image file, so counting both doubles them. *Recommendation:* exclude drives whose location is `"File"` from the totals, as `diskRates` above does.

---

### Task 5: Battery

Charge %, history, health and power for the internal battery (parent spec §2 goal 2, §5.5; UI spec §5.2 Battery row, §7 items 2 and 4). Copies `CPUFeature`'s layout exactly. Split into 5.1 SystemKit readers, 5.2 snapshot and model, 5.3 dropdown, 5.4 monitor.

All commands use: `swift test --package-path Packages/GaugeKit --scratch-path /private/tmp/gauge-battery --filter <Suite>`.

Facts measured on the maintainer's Mac16,5 (macOS 27), used as fixture values below:
- `AppleSmartBattery` top level has `CycleCount` 175, `Voltage` 12165, `Amperage`/`InstantAmperage`, `IsCharging`, `ExternalConnected`, `FullyCharged`, `MaxCapacity` 100, `CurrentCapacity` 80 (percent). `DesignCapacity` 8579, `NominalChargeCapacity` 7623 and `AppleRawMaxCapacity` 7379 exist **only inside the nested `BatteryData` dictionary**. There is **no `Temperature` key** at all.
- System Settings shows *Condition: Normal, Maximum Capacity: 89%, Cycle Count: 175*. 7623 / 8579 = 0.8886 → 89 %, so **Maximum Capacity = NominalChargeCapacity ÷ DesignCapacity** (AppleRawMaxCapacity gives 86 %, wrong).
- `pmset` reports "AC attached; not charging" at 80 % (charge hold): plugged in, not charging, not full is a normal state.

#### Task 5.1: SystemKit power readers

**Files:**
- Create: `Packages/GaugeKit/Sources/SystemKit/Power/PowerSources.swift`
- Create: `Packages/GaugeKit/Sources/SystemKit/Power/SmartBattery.swift`
- Test: `Packages/GaugeKit/Tests/SystemKitTests/Power/PowerSourcesTests.swift`
- Test: `Packages/GaugeKit/Tests/SystemKitTests/Power/SmartBatteryTests.swift`

**Interfaces:**
- Consumes: `SystemKitError.serviceNotFound(String)`, `SMCConnection`, `SMCKey` (existing).
- Produces:
  ```swift
  public struct PowerSourceStatus: Sendable, Equatable {
      public let currentCapacity: Int, maxCapacity: Int      // IOPS percent units
      public let isOnACPower: Bool, isCharging: Bool, isCharged: Bool
      public let minutesToEmpty: Int?, minutesToFull: Int?   // nil = "calculating" (-1) or absent
      public let healthCondition: String?                    // kIOPSBatteryHealthConditionKey, nil when healthy
  }
  public struct PowerAdapterDetails: Sendable, Equatable { public let watts: Int?; public let name: String? }
  public enum PowerSources {
      public static func internalBattery() -> PowerSourceStatus?          // nil: no internal battery
      public static func adapter() -> PowerAdapterDetails?                 // IOPSCopyExternalPowerAdapterDetails
      static func parseBattery(_ description: [String: Any]) -> PowerSourceStatus?
      static func parseAdapter(_ details: [String: Any]) -> PowerAdapterDetails
  }
  public struct SmartBatteryProperties: Sendable, Equatable {
      public let cycleCount: Int?, designCapacity: Int?, nominalChargeCapacity: Int?
      public let voltageMillivolts: Int?, amperageMilliamps: Int?          // amperage signed: + charging
      public let temperatureCelsius: Double?
  }
  public enum SmartBattery {
      public static func read() throws -> SmartBatteryProperties          // throws .serviceNotFound("AppleSmartBattery")
      static func parse(_ properties: [String: Any]) -> SmartBatteryProperties
      public static func smcTemperature(_ smc: SMCConnection) -> Double?  // key "TB0T", nil if absent
  }
  ```

- [ ] **Step 1: Write the failing tests**

```swift
// PowerSourcesTests
@Test func parsesInternalBatteryOnACNotCharging() {
    let status = PowerSources.parseBattery([
        "Type": "InternalBattery", "Is Present": true, "Current Capacity": 80, "Max Capacity": 100,
        "Power Source State": "AC Power", "Is Charging": false, "Is Charged": false,
        "Time to Empty": 0, "Time to Full Charge": 0])
    #expect(status == PowerSourceStatus(currentCapacity: 80, maxCapacity: 100, isOnACPower: true,
        isCharging: false, isCharged: false, minutesToEmpty: 0, minutesToFull: 0, healthCondition: nil))
}
@Test func calculatingTimeIsNil()            // "Time to Empty": -1 → minutesToEmpty == nil
@Test func ignoresNonInternalAndAbsentSources() // "Type": "UPS" → nil; "Is Present": false → nil
@Test func keepsHealthCondition()            // "BatteryHealthCondition": "Check Battery" → healthCondition == "Check Battery"
@Test func parsesAdapter()                   // ["Watts": 140, "Name": "140W USB-C Power Adapter"] → (140, "140W USB-C Power Adapter")
@Test func internalBatteryIsNilOrPlausible() // not .hardware (IOPS works on VMs): if non-nil, 0...100 ~= currentCapacity, maxCapacity > 0

// SmartBatteryTests
@Test func readsNestedBatteryDataWhenTopLevelLacksIt() {
    let props = SmartBattery.parse([
        "CycleCount": 175, "Voltage": 12165, "Amperage": 0,
        "BatteryData": ["DesignCapacity": 8579, "NominalChargeCapacity": 7623]])
    #expect(props.cycleCount == 175)
    #expect(props.designCapacity == 8579)
    #expect(props.nominalChargeCapacity == 7623)
    #expect(props.voltageMillivolts == 12165)
    #expect(props.temperatureCelsius == nil)
}
@Test func topLevelWinsOverBatteryData()     // top "DesignCapacity": 6000, nested 8579 → 6000
@Test func negativeAmperageStoredUnsigned() {
    // The registry stores negative currents as UInt64 two's complement.
    let props = SmartBattery.parse(["Amperage": UInt64(bitPattern: -1520)])
    #expect(props.amperageMilliamps == -1520)
}
@Test func temperatureIsHundredthsOfDegree() // "Temperature": 3051 → 30.51 (abs diff < 0.001)
@Test(.tags(.hardware), .enabled(if: !skipHardware && PowerSources.internalBattery() != nil))
func realBatteryIsPlausible() throws         // read(): cycleCount ≥ 0; designCapacity > 0
```

- [ ] **Step 2: Run** `--filter SystemKitTests.PowerSourcesTests` and `--filter SystemKitTests.SmartBatteryTests`. Expected: FAIL, "cannot find 'PowerSources' in scope".

- [ ] **Step 3: Implement.** `import IOKit.ps`. `internalBattery()`: `IOPSCopyPowerSourcesInfo` → `IOPSCopyPowerSourcesList` → `IOPSGetPowerSourceDescription`, first one `parseBattery` accepts (`kIOPSTypeKey == kIOPSInternalBatteryType`, `kIOPSIsPresentKey` true). Map `kIOPSPowerSourceStateKey == kIOPSACPowerValue` to `isOnACPower`; time values `< 0` to nil. `SmartBattery.read()`: `IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))`, `IORegistryEntryCreateCFProperties`, release the service. `parse` looks each capacity key up at top level, then in `BatteryData`. Integers arrive as `NSNumber`: read amperage as `Int64(truncatingIfNeeded: number.uint64Value)` when `number.int64Value` overflows. `Temperature` is hundredths of °C. `smcTemperature` reads `SMCKey("TB0T")` and returns `value.number`, nil on any throw or a value outside 0...100.

- [ ] **Step 4: Run** the same filters. Expected: PASS.

- [ ] **Step 5: Commit**
```bash
git add Packages/GaugeKit/Sources/SystemKit/Power Packages/GaugeKit/Tests/SystemKitTests/Power
git commit -m "feat(systemkit): read power sources and AppleSmartBattery"
```

#### Task 5.2: Snapshot, reader and model

**Files:**
- Create: `Sources/BatteryFeature/LocalizedStringResource+Module.swift` (`.batteryFeature`, copy of CPU's)
- Create: `Sources/BatteryFeature/Reader/BatteryReading.swift`, `Sources/BatteryFeature/Reader/BatterySnapshotBuilder.swift`
- Create: `Sources/BatteryFeature/Model/BatteryModel.swift`
- Create: `Sources/BatteryFeature/Resources/Localizable.xcstrings`
- Test: `Tests/BatteryFeatureTests/BatterySnapshotBuilderTests.swift`, `Tests/BatteryFeatureTests/BatteryModelTests.swift`, `Tests/BatteryFeatureTests/Support/FakeBatteryReader.swift`

(All paths under `Packages/GaugeKit/`.)

**Interfaces:**
- Consumes: Task 5.1's `PowerSourceStatus`, `PowerAdapterDetails`, `SmartBatteryProperties`, `PowerSources`, `SmartBattery`; `RingBuffer`, `SampleStatus`, `LoadState`, `Log`.
- Produces:
  ```swift
  public enum ChargingState: Sendable, Equatable { case charging, discharging, notCharging, charged }
  public enum BatteryCondition: Sendable, Equatable { case normal, serviceRecommended }
  public struct BatterySnapshot: Sendable, Equatable {
      public let charge: Double                 // 0...1
      public let state: ChargingState
      public let isOnACPower: Bool
      public let minutesRemaining: Int?         // to full when charging, to empty when discharging
      public let condition: BatteryCondition
      public let maximumCapacity: Double?       // 0...1, nominal ÷ design
      public let cycleCount: Int?
      public let adapter: PowerAdapterDetails?  // nil on battery power
      public let batteryWatts: Double?          // signed: + charging, − discharging
      public let temperatureCelsius: Double?
  }
  public protocol BatteryReading: Sendable {
      func hasBattery() -> Bool
      func read() throws -> BatterySnapshot
  }
  public struct SystemBatteryReader: BatteryReading { public init() }
  func makeSnapshot(status: PowerSourceStatus, battery: SmartBatteryProperties?,
                    adapter: PowerAdapterDetails?, smcTemperature: Double?) -> BatterySnapshot
  @MainActor @Observable public final class BatteryModel {
      public private(set) var snapshot: BatterySnapshot?
      public private(set) var history: RingBuffer<Double>   // charge fractions
      public private(set) var status: SampleStatus          // .stale until first read
      var displayedSnapshot: BatterySnapshot?               // nil when .unavailable
      public init(reader: any BatteryReading, historyCapacity: Int = 300)
      public func sample() async
  }
  ```

- [ ] **Step 1: Write the failing tests**

```swift
// BatterySnapshotBuilderTests — fixture `status(...)` and `battery(...)` helpers default to the Mac16,5 values above.
@Test func maximumCapacityMatchesSystemSettings() {
    let snap = makeSnapshot(status: status(), battery: battery(design: 8579, nominal: 7623), adapter: nil, smcTemperature: nil)
    #expect(Formatters.percent(snap.maximumCapacity!) == Formatters.percent(0.89))
    #expect(snap.cycleCount == 175)
    #expect(snap.charge == 0.8)
}
@Test func stateFromFlags() {
    #expect(makeSnapshot(status: status(ac: false, charging: false), ...).state == .discharging)
    #expect(makeSnapshot(status: status(ac: true, charging: true), ...).state == .charging)
    #expect(makeSnapshot(status: status(ac: true, charging: false, charged: true), ...).state == .charged)
    #expect(makeSnapshot(status: status(ac: true, charging: false, charged: false), ...).state == .notCharging)
}
@Test func minutesFollowState()               // charging → minutesToFull 38; discharging → minutesToEmpty 192; notCharging/charged → nil
@Test func zeroMinutesMeansUnknown()          // minutesToEmpty 0 while discharging → nil (IOPS reports 0 before its first estimate)
@Test func batteryWattsIsVoltageTimesAmperage() // 12165 mV × −1520 mA → −18.49 W (abs diff < 0.01); amperage nil → nil
@Test func conditionServiceRecommendedWhenHealthConditionSet() // "Check Battery" → .serviceRecommended; nil → .normal
@Test func temperaturePrefersRegistryThenSMC()   // registry 30.51 + smc 33 → 30.51; registry nil + smc 33 → 33; both nil → nil
@Test func missingDesignCapacityGivesNilMaximum() // design nil or 0 → maximumCapacity nil (no divide by zero)
@Test func chargeClampsAndHandlesZeroMax()       // current 105/max 100 → 1.0; max 0 → 0

// BatteryModelTests (copy CPUModelTests' style; FakeBatteryReader mirrors FakeCPUReader with a scripted [Result<BatterySnapshot, any Error>] and a fixed hasBattery)
@Test func firstSuccessfulSampleIsImmediatelyReady() // no baseline: after one sample snapshot != nil, history.last == 0.8, status == .ok
@Test func readerFailureMarksStaleThenUnavailable()  // ok, fail → .stale & displayedSnapshot == last good; fail, fail → .unavailable & displayedSnapshot == nil
@Test func firstReadFailingIsUnavailable()           // fail → .unavailable
@Test func historyKeepsCapacity()                    // capacity 3, 5 samples → history.count == 3
```

- [ ] **Step 2: Run** `--filter BatteryFeatureTests`. Expected: FAIL, "cannot find 'makeSnapshot' in scope".

- [ ] **Step 3: Implement.** `makeSnapshot` is pure, in `BatterySnapshotBuilder.swift`. `SystemBatteryReader.read()` calls `PowerSources.internalBattery()` (nil → throw `SystemKitError.serviceNotFound("InternalBattery")`), `try? SmartBattery.read()`, `PowerSources.adapter()` only when `isOnACPower`, and `SmartBattery.smcTemperature` only when the registry has no temperature; it holds `private let smc: SMCConnection?` created once with `try? SMCConnection()`. `hasBattery()` is `PowerSources.internalBattery() != nil`. The model copies `CPUModel`'s failure policy (`failuresUntilUnavailable = 3`, `Task.detached(priority: .utility)` read, log only on status change, category `"battery"`) without the baseline logic.

- [ ] **Step 4: Run** `--filter BatteryFeatureTests`. Expected: PASS.

- [ ] **Step 5: Commit**
```bash
git add Packages/GaugeKit/Sources/BatteryFeature Packages/GaugeKit/Tests/BatteryFeatureTests
git commit -m "feat(battery): add battery snapshot, reader and model"
```

#### Task 5.3: Dropdown

**Files:**
- Create: `Sources/BatteryFeature/Views/BatteryDetailView.swift`, `Views/BatteryHealthTile.swift`, `Views/BatteryPowerTile.swift`, `Views/BatteryText.swift`, `Views/BatteryDetailPreviews.swift`
- Modify: `Sources/BatteryFeature/Resources/Localizable.xcstrings`
- Test: `Tests/BatteryFeatureTests/BatteryTextTests.swift`

**Interfaces:**
- Consumes: `BatteryModel`, `BatterySnapshot` (5.2); GaugeUI `DropdownContainer`, `DropdownHeader`, `Tile`, `HistoryChart`, `ChartSeries`, `GaugeColor.battery`, `LoadingIndicator`, `dimmedWhenUnavailable`, and **`ValueRow`** (Shared additions); `Formatters.percent`, `Formatters.temperature`, `SettingsStore.temperatureUnit`.
- Produces: `struct BatteryDetailView: View { init(model: BatteryModel, temperatureUnit: @escaping @MainActor () -> TemperatureUnit) }` and pure text helpers:
  ```swift
  enum BatteryText {
      static func context(state: ChargingState, minutes: Int?) -> String
      static func duration(minutes: Int) -> String   // Duration.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
      static func condition(_ c: BatteryCondition) -> String
      static func rate(watts: Double?) -> BatteryRate   // struct BatteryRate: Equatable { let label: String; let value: String }
      static func adapter(_ a: PowerAdapterDetails?) -> String
  }
  ```

Layout (UI spec §5.2): header `Battery` / `BatteryText.context` / charge % (`isLoading` as CPU). Graph tile: `HistoryChart` with one series `"charge"`, `GaugeColor.battery`, range `0...1`, not stacked, label "Battery charge history". **Health** tile rows: Condition, Maximum Capacity, Cycle Count. **Power** tile rows: Power Source ("Power Adapter" / "Battery"), Adapter, the rate row, Temperature (in the user's unit). Missing values show "—" via `ValueRow`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func contextLines() {
    #expect(BatteryText.duration(minutes: 38) == "38 min")
    #expect(BatteryText.context(state: .charging, minutes: 38) == "Charging · Full in 38 min")
    #expect(BatteryText.context(state: .charging, minutes: nil) == "Charging")
    #expect(BatteryText.context(state: .discharging, minutes: 192) == "On Battery · \(BatteryText.duration(minutes: 192)) left")
    #expect(BatteryText.context(state: .discharging, minutes: nil) == "On Battery · Calculating…")
    #expect(BatteryText.context(state: .notCharging, minutes: nil) == "Plugged In · Not Charging")
    #expect(BatteryText.context(state: .charged, minutes: nil) == "Fully Charged")
}
@Test func conditionUsesSystemSettingsTerms() // .normal → "Normal"; .serviceRecommended → "Service Recommended"
@Test func rateLabelFollowsSign() {
    #expect(BatteryText.rate(watts: 12.34) == BatteryRate(label: "Charging", value: "12.3 W"))
    #expect(BatteryText.rate(watts: -8.06) == BatteryRate(label: "Discharging", value: "8.1 W"))
    #expect(BatteryText.rate(watts: 0.01) == BatteryRate(label: "Battery Power", value: "0 W"))   // |w| < 0.05 is idle
    #expect(BatteryText.rate(watts: nil) == BatteryRate(label: "Battery Power", value: "—"))
}
@Test func adapterText() // name present → name; watts only → "140 W"; nil → "Not Connected"
```

- [ ] **Step 2: Run** `--filter BatteryFeatureTests.BatteryTextTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the helpers (strings via `String(localized:bundle: .module)`) and the views, copying `CPUDetailView`'s structure. Previews feed `FakeBatteryReader`-style snapshots: charging, discharging, unavailable.
- [ ] **Step 4: Run** the same filter. Expected: PASS.
- [ ] **Step 5: Commit** `git add Packages/GaugeKit/Sources/BatteryFeature Packages/GaugeKit/Tests/BatteryFeatureTests && git commit -m "feat(battery): add battery dropdown"`

#### Task 5.4: Monitor and menu bar item

**Files:**
- Create: `Sources/BatteryFeature/BatteryMonitor.swift`
- Test: `Tests/BatteryFeatureTests/BatteryMonitorTests.swift`

**Interfaces:**
- Consumes: 5.2's `BatteryModel`, `BatteryReading`; 5.3's `BatteryDetailView`; `Feature`, `MenuBarItem`, `MenuBarReading`, `WarningRule`, `DropdownMenuItem`, `SettingsStore`, `Sampler`.
- Produces: `public final class BatteryMonitor: Feature` with `id = "battery"`, `symbolName = "battery.100percent"`, `public convenience init(reader: any BatteryReading = SystemBatteryReader())`, `init(reader:settings: SettingsStore)`, `static func menuBarReading(_ model: BatteryModel) -> MenuBarReading`, `static let batterySettingsURL: URL`, `settingsView` returns `nil`, `menuItems` = ["Open Battery Settings…"].

- [ ] **Step 1: Write the failing tests**

```swift
@Test func contributesOneBatteryItem() throws {
    let monitor = BatteryMonitor(reader: FakeBatteryReader([], hasBattery: true))
    #expect(BatteryMonitor.id == "battery")
    #expect(String(localized: BatteryMonitor.displayName) == "Battery")
    let item = try #require(monitor.menuBarItems.first)
    #expect(monitor.menuBarItems.map(\.id) == ["battery"])
    #expect(item.supportedStyles == MenuBarStyle.allCases)
    #expect(item.defaultEnabled)
    #expect(item.widestValueText == Formatters.percent(1))
    #expect(item.warningRule == WarningRule(comparison: .below, range: 0.05...0.5, step: 0.05,
                                            defaultThreshold: 0.2, defaultEnabled: true))
    #expect(item.formatThreshold(0.2) == Formatters.percent(0.2))
}
@Test func desktopMacIsUnavailableAndOffByDefault() {
    let monitor = BatteryMonitor(reader: FakeBatteryReader([], hasBattery: false))
    #expect(monitor.isAvailable == false)
    #expect(monitor.menuBarItems.first?.defaultEnabled == false)
}
@Test func readingShowsChargeAsValueAndFraction() async // 0.8 discharging → valueText == Formatters.percent(0.8), fraction == 0.8, warningValue == 0.8, history == [0.8]
@Test func noWarningWhileOnACPower() async {
    // 0.15 charge, state .charging, and again .notCharging: warningValue == nil, so 20 % never turns red.
}
@Test func lowBatteryOnBatteryTriggersDefaultRule() async // 0.15 discharging: rule.isTriggered(value: reading.warningValue, threshold: 0.2, enabled: true) == true
@Test func readingIsUnavailableUntilFirstSample()          // valueText == nil, fraction == nil
@Test func openBatterySettingsItem() {
    #expect(BatteryMonitor.batterySettingsURL.absoluteString == "x-apple.systempreferences:com.apple.Battery-Settings.extension")
    #expect(monitor.menuItems.map(\.id) == ["batterySettings"])
    #expect(String(localized: monitor.menuItems[0].title) == "Open Battery Settings…")
}
@Test func startSamplesImmediatelyAndStopCancels() async // copy CPUMonitorTests' waitUntil pattern: after start, model.status == .ok within 2 s; after stop, reader count stops growing over 2 ticks
@Test func detailDidOpenSamplesNow() async               // readCount increases without a tick
```

- [ ] **Step 2: Run** `--filter BatteryFeatureTests.BatteryMonitorTests`. Expected: FAIL.
- [ ] **Step 3: Implement.** `isAvailable` is `reader.hasBattery()` evaluated **once in `init`** and stored (it is read on every app render path). `defaultEnabled: isAvailable`. Item: `tint: .green`, caption "Battery", summary "Battery charge.". `menuBarReading`: `warningValue` is `nil` when `snapshot.isOnACPower` (covers charging, not charging and charged; see Open question 1). `detailView` passes `{ settings.temperatureUnit }`. "Open Battery Settings…" calls `NSWorkspace.shared.open(batterySettingsURL)` and logs `false` returns. `start`/`stop`/`detailDidOpen` copy `CPUMonitor` minus the process and preferences logic; `detailDidClose` does nothing.
- [ ] **Step 4: Run** `--filter BatteryFeatureTests` and `--filter SystemKitTests`. Expected: all PASS.
- [ ] **Step 5: Commit** `git add Packages/GaugeKit/Sources/BatteryFeature Packages/GaugeKit/Tests/BatteryFeatureTests && git commit -m "feat(battery): add battery monitor and menu bar item"`

#### Task 0 inputs from this task (Battery)

- **Package.swift**
  ```swift
  .target(
      name: "BatteryFeature", dependencies: ["GaugeCore", "GaugeUI", "SystemKit"],
      resources: [.process("Resources/Localizable.xcstrings")]),
  .testTarget(
      name: "BatteryFeatureTests", dependencies: ["BatteryFeature", "GaugeCore", "GaugeUI", "SystemKit"]),
  ```
  Add `"BatteryFeature"` to `GaugeFeatures`' dependencies. SystemKit already links IOKit through `CPrivateHID`; no linker change needed for `IOKit.ps`.
- **Registry:** `import BatteryFeature`; append `BatteryMonitor()` last in `makeAll()` (parent spec §5.3 order).
- **Placeholder:** Task 0 should create `Sources/BatteryFeature/Resources/Localizable.xcstrings` (empty catalog) and one stub source file so the package resolves before Task 5 runs; Task 5 overwrites both.
- **Shared addition, GaugeUI** `Sources/GaugeUI/Dropdown/ValueRow.swift` (UI spec §5.1 "Rows"; Memory, Sensors, Network and Disk need it too):
  ```swift
  /// A label leading and a value trailing in monospaced digits and `.secondary`; nil shows "—".
  public struct ValueRow: View {
      public init(label: LocalizedStringResource, value: String?)
      public init(label: String, value: String?)   // for labels already localized, e.g. BatteryText.rate
  }
  ```

#### Review Focus

1. **Desktop Mac or VM with no battery.** `isAvailable` false, item off by default, and IOPS returning no internal battery never crashes. Pinned by `desktopMacIsUnavailableAndOffByDefault`, `ignoresNonInternalAndAbsentSources`, `internalBatteryIsNilOrPlausible`.
2. **Plugged in but not charging (charge hold at 80 %, optimized charging).** The header must not say "Charging", and no low-battery red. Pinned by `stateFromFlags`, `contextLines`, `noWarningWhileOnACPower`.
3. **Registry layout differs by macOS version.** `DesignCapacity`/`NominalChargeCapacity` nested in `BatteryData`, `Temperature` missing, negative amperage stored unsigned. Pinned by `readsNestedBatteryDataWhenTopLevelLacksIt`, `negativeAmperageStoredUnsigned`, `temperaturePrefersRegistryThenSMC`, `missingDesignCapacityGivesNilMaximum`.
4. **"Calculating…" time.** IOPS gives -1 (and 0) right after unplugging; it must not show "Full in 0 min" or "0 min left". Pinned by `calculatingTimeIsNil`, `zeroMinutesMeansUnknown`.
5. **Battery read failing mid-run** (service reset after sleep). Last good values stay as stale, then "—". Pinned by `readerFailureMarksStaleThenUnavailable`.

#### Open questions

1. **"Not while charging": what counts?** The spec says "not while charging", but a Mac can be plugged in and not charging (charge hold). **Recommend:** no warning whenever on AC power, because low charge on a connected adapter isn't trouble the user can fix by plugging in.
2. **Battery temperature source.** The spec lists temperature, but current macOS has no `Temperature` key in `AppleSmartBattery`. **Recommend:** registry first, then SMC `TB0T` through the existing `SystemKit.SMCConnection` (both public SystemKit API; no new private API), else "—". The alternative is to drop the row on macOS versions without the key.
3. **Maximum Capacity formula.** No spec defines it. **Recommend:** `NominalChargeCapacity ÷ DesignCapacity`, which gives 89 % on the maintainer's Mac, the same as System Settings, where `AppleRawMaxCapacity` gives 86 %. Needs confirming on one more Mac.

---

### Task 6: Updates (Sparkle)

Sparkle **2.10.1** ("Golden Gate Bump", published 2026-10-25; checked with `gh api repos/sparkle-project/Sparkle/releases/latest` on 2026-12-07). The foundation plan already pinned this version. Release assets:
- `Sparkle-2.10.1.tar.xz`, sha256 `1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27`. It holds the `bin/` tools used by release.yml.
- `Sparkle-for-Swift-Package-Manager.zip`, sha256 `4c2e48a3e50ebcc2c88a58a4c7264a1a99c3c31857ce754357afb9cdb323022a`. SPM resolves this one itself.

**Specs:** menubar §2 anti-goals (consent), §3 (Sparkle is an allowed runtime dependency), §9 and §12.2 (unsigned v1: `.dmg` plus an EdDSA-signed appcast); native-ui §5.4 (General page; About has "Check for Updates…"); target mock `.superpowers/sdd/2026-12-07-gauge-native-ui/target-settings-glass.png` (Updates group).

**Exception to the drafting brief.** This task lives in the app target, which `swift test` cannot reach, so its tests run with `xcodebuild` in a private DerivedData path:
`xcodebuild test -project App/Gauge.xcodeproj -scheme Gauge -destination 'platform=macOS,arch=arm64' -derivedDataPath /private/tmp/gauge-updates -only-testing:GaugeTests/<Suite>`.
It needs the `GaugeTests` target and the Sparkle package from Task 0 (see "Task 0 needs").

**Design decisions**
- **Consent is Sparkle's standard prompt, not one we write.** Info.plist does *not* set `SUEnableAutomaticChecks`. Without it, Sparkle asks once, on the second launch, and makes no request on the first.
  - `SUEnableSystemProfiling` stays unset, so a check sends nothing beyond the appcast GET.
  - Turning the Settings toggle on or off writes Sparkle's own `SUEnableAutomaticChecks` default. That records consent, so the prompt is never shown afterwards.
  - "Check Now" and "Check for Updates…" are manual checks, which the spec allows before consent.
- **One feed constant.** `UpdateConfiguration.feedURLString = "https://github.com/OWNER/gauge/releases/latest/download/appcast.xml"`.
  - The app hands it to Sparkle through `SPUUpdaterDelegate.feedURLString(for:)`. Info.plist has **no `SUFeedURL`**, so there is one place to edit.
  - `releases/latest/download/` always points at the newest non-prerelease, so each release only needs to upload its own `appcast.xml`.
- **A placeholder build never touches the network.** The updater is created with `startingUpdater: false`. `start()` runs only when `UpdateConfiguration.isConfigured` is true: the feed URL no longer contains `OWNER`, and `SUPublicEDKey` decodes to 32 bytes.
  - Otherwise Sparkle would show a "failed to start" alert on every dev launch, or send requests to a real `github.com/OWNER` account.
  - In that state the Settings section disables both controls and says why.
- **Sparkle stays in one file.** `SparkleUpdater.swift` is the only file that imports Sparkle. Everything else talks to the `UpdaterControlling` protocol, so tests use a fake.

**Files** (all App files are in the synced folder `App/Gauge/`, so new `.swift` files need no pbxproj edit)
- Create: `App/Gauge/Updates/UpdateConfiguration.swift`: the feed constant and the "is this build configured" check.
- Create: `App/Gauge/Updates/UpdaterControlling.swift`: the protocol the model talks to.
- Create: `App/Gauge/Updates/SparkleUpdater.swift`: the Sparkle wrapper and its delegates.
- Create: `App/Gauge/Updates/UpdateStatusFormatter.swift`: builds the "Gauge 1.0 · last checked today at 09:12" line.
- Create: `App/Gauge/Updates/UpdatesModel.swift`: the `@Observable` state behind the Settings section.
- Create: `App/Gauge/Updates/UpdatesSettingsSection.swift`: the "Updates" `SettingsGroup`.
- Modify: `App/Gauge/GeneralSettingsPane.swift`: insert `UpdatesSettingsSection()` after the interval group. This is the Updates section of General.
- Modify: `App/Gauge/AppDelegate.swift`: own `SparkleUpdater` and `UpdatesModel`, and call `updater.start()` in `applicationDidFinishLaunching`. *Outside the stated ownership; see Open question 1.*
- Modify: `App/Gauge/GaugeApp.swift`: `.environment(appDelegate.updatesModel)` on `SettingsView`. *Open question 1.*
- Modify: `App/Gauge/AboutPane.swift`: add one row, a "Check for Updates…" button, as native-ui §5.4 requires. *Open question 1.*
- Modify: `App/Gauge/Localizable.xcstrings`: Xcode extracts the new keys when it builds (`SWIFT_EMIT_LOC_STRINGS = YES`).
- Create: `App/GaugeTests/Updates/UpdateConfigurationTests.swift`, `UpdateStatusFormatterTests.swift`, `UpdatesModelTests.swift`, `InfoPlistUpdateKeysTests.swift`, and `FakeUpdater.swift`.
- Create: `.github/workflows/release.yml`.
- Create: `docs/RELEASING.md`. Modify: `README.md` (Install and Privacy paragraphs).

**Interfaces**
- Consumes:
  - Sparkle: `SPUStandardUpdaterController(startingUpdater:updaterDelegate:userDriverDelegate:)`, `.startUpdater()`, `.updater`, `.checkForUpdates(_:)`.
  - On `SPUUpdater`: `automaticallyChecksForUpdates`, `canCheckForUpdates` (KVO), `lastUpdateCheckDate`.
  - Delegates: `SPUUpdaterDelegate.feedURLString(for:)`, `updater(_:didFinishUpdateCycleFor:error:)`, `SPUStandardUserDriverDelegate.supportsGentleScheduledUpdateReminders`.
  - App parts: `SettingsPage`, `SettingsGroup(_ title:content:)`, `SettingsSwitchToggleStyle` and `LabeledContent` rows (App/Gauge/SettingsGroup.swift).
- Produces (app-internal; no other task consumes these):
  - `enum UpdateConfiguration { static let feedURLString: String; static let placeholderOwner = "OWNER"; static let publicKeyInfoKey = "SUPublicEDKey"; static func isConfigured(feedURLString: String, publicEDKey: String?) -> Bool; static var isConfigured: Bool }`
  - `@MainActor protocol UpdaterControlling: AnyObject { var automaticallyChecksForUpdates: Bool { get set }; var canCheckForUpdates: Bool { get }; var lastUpdateCheckDate: Date? { get }; func checkForUpdates(); var onStateChange: (@MainActor () -> Void)? { get set } }`
  - `@MainActor final class SparkleUpdater: NSObject, UpdaterControlling, SPUUpdaterDelegate, SPUStandardUserDriverDelegate { init(); func start() }`
  - `enum UpdateStatusFormatter { static func statusLine(version: String, lastChecked: Date?, now: Date, calendar: Calendar, locale: Locale) -> String }`
  - `@MainActor @Observable final class UpdatesModel { init(updater: any UpdaterControlling, isConfigured: Bool, appVersion: String, now: @escaping @MainActor () -> Date = Date.init); var automaticallyChecks: Bool { get set }; var canCheckNow: Bool { get }; var isConfigured: Bool { get }; var statusLine: String { get }; func checkNow(); func refresh() }`

#### Task 6.1: Configuration, the Sparkle wrapper and Info.plist keys

- [ ] **Step 1: Write the failing tests** (`UpdateConfigurationTests`, Swift Testing, `@testable import Gauge`)

```swift
@Test func placeholderOwnerIsNotConfigured() {
    #expect(!UpdateConfiguration.isConfigured(
        feedURLString: "https://github.com/OWNER/gauge/releases/latest/download/appcast.xml",
        publicEDKey: validKey))              // validKey = base64 of 32 zero bytes
}
@Test func placeholderKeyIsNotConfigured() {
    #expect(!UpdateConfiguration.isConfigured(feedURLString: realFeed, publicEDKey: "REPLACE_WITH_SPARKLE_PUBLIC_ED_KEY"))
    #expect(!UpdateConfiguration.isConfigured(feedURLString: realFeed, publicEDKey: nil))
    #expect(!UpdateConfiguration.isConfigured(feedURLString: realFeed, publicEDKey: base64Of31Bytes))
}
@Test func realOwnerAndKeyIsConfigured() {   // realFeed = ".../github.com/octo/gauge/..."
    #expect(UpdateConfiguration.isConfigured(feedURLString: realFeed, publicEDKey: validKey))
}
@Test func feedIsHTTPSLatestAppcast() {
    #expect(UpdateConfiguration.feedURLString.hasPrefix("https://github.com/"))
    #expect(UpdateConfiguration.feedURLString.hasSuffix("/releases/latest/download/appcast.xml"))
}
@Test func nonHTTPSFeedIsNotConfigured() {
    #expect(!UpdateConfiguration.isConfigured(feedURLString: "http://github.com/octo/gauge/a.xml", publicEDKey: validKey))
}
```

  `InfoPlistUpdateKeysTests` reads `Bundle.main.infoDictionary`. In a hosted test, `Bundle.main` is Gauge.app.

```swift
@Test func consentIsLeftToSparkle() {
    let info = Bundle.main.infoDictionary ?? [:]
    #expect(info["SUEnableAutomaticChecks"] == nil)   // Sparkle asks on 2nd launch
    #expect(info["SUEnableSystemProfiling"] == nil)    // nothing extra is sent
    #expect(info["SUFeedURL"] == nil)                  // single source: UpdateConfiguration
    #expect(info["SUPublicEDKey"] is String)
}
```

- [ ] **Step 2: Run it and confirm it fails.** Run the command above with `-only-testing:GaugeTests/UpdateConfigurationTests -only-testing:GaugeTests/InfoPlistUpdateKeysTests`. Expected: build failure, "cannot find 'UpdateConfiguration' in scope".
- [ ] **Step 3: Implement `UpdateConfiguration`.**
  - `isConfigured` requires all of: the feed parses as a `URL` with scheme `https`; the string doesn't contain `"/\(placeholderOwner)/"`; and `Data(base64Encoded: key)?.count == 32`.
  - `static var isConfigured` reads `Bundle.main.object(forInfoDictionaryKey: publicKeyInfoKey) as? String`.
  - A doc comment on `feedURLString` says: "Replace OWNER with the GitHub account that hosts the repository (see docs/RELEASING.md)."
- [ ] **Step 4: Implement `UpdaterControlling` and `SparkleUpdater`.**
  - `SparkleUpdater` holds `SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)`, built in `init` after `super.init()`, so make it a lazy or implicitly unwrapped `let`.
  - `start()`: `guard UpdateConfiguration.isConfigured else { log .info "updates not configured"; return }`, then `controller.startUpdater()`.
  - `checkForUpdates()` calls `controller.checkForUpdates(nil)`, but only when `canCheckForUpdates`.
  - `feedURLString(for:)` returns `UpdateConfiguration.feedURLString`.
  - `supportsGentleScheduledUpdateReminders` returns `true` (Gauge is `LSUIElement`).
  - `updater(_:didFinishUpdateCycleFor:error:)` logs the error with `Log.logger(category: "updates")`, `privacy: .public` for `localizedDescription`, then calls `onStateChange`. It never shows a second alert; Sparkle already showed one.
  - KVO on `updater.canCheckForUpdates` also calls `onStateChange`.
  - Use `@preconcurrency import Sparkle` only if Swift 6 strict checking rejects the delegate conformances.
- [ ] **Step 5: Run the tests and confirm they pass.** Same command. Expected: `** TEST SUCCEEDED **`. `InfoPlistUpdateKeysTests` passes only once Task 0 has added `SUPublicEDKey`.
- [ ] **Step 6: Commit.** `git add App/Gauge/Updates/UpdateConfiguration.swift App/Gauge/Updates/UpdaterControlling.swift App/Gauge/Updates/SparkleUpdater.swift App/GaugeTests/Updates` then `git commit -m "feat(updates): wire Sparkle behind a configured-build check"`.

#### Task 6.2: Model, status line and the Settings "Updates" section

- [ ] **Step 1: Write the failing tests.**

  `UpdateStatusFormatterTests` fixes `calendar` to Gregorian in UTC, `locale = Locale(identifier: "en_GB")`, and `now = 2026-12-07 10:00 UTC`:

```swift
@Test func checkedToday()     { #expect(line(lastChecked: "2026-12-07T09:12Z") == "Gauge 1.0 · last checked today at 09:12") }
@Test func checkedYesterday() { #expect(line(lastChecked: "2026-12-06T18:40Z") == "Gauge 1.0 · last checked yesterday at 18:40") }
@Test func checkedEarlier()   { #expect(line(lastChecked: "2026-12-01T09:12Z") == "Gauge 1.0 · last checked 1 Dec 2026 at 09:12") }
@Test func neverChecked()     { #expect(line(lastChecked: nil) == "Gauge 1.0 · never checked") }
```

  `UpdatesModelTests` uses `FakeUpdater: UpdaterControlling`. It records `checkCount` and has settable `canCheckForUpdates`, `lastUpdateCheckDate` and `automaticallyChecksForUpdates`, starting at `false`, `nil` and `false`:

```swift
@Test func toggleStartsOffBeforeConsent() { #expect(model().automaticallyChecks == false) }
@Test func toggleWritesThrough() { let (m, f) = pair(); m.automaticallyChecks = true; #expect(f.automaticallyChecksForUpdates) }
@Test func checkNowCallsUpdaterOnce() { let (m, f) = pair(canCheck: true); m.checkNow(); #expect(f.checkCount == 1) }
@Test func checkNowDisabledWhileChecking() { let (m, f) = pair(canCheck: false); #expect(!m.canCheckNow); m.checkNow(); #expect(f.checkCount == 0) }
@Test func unconfiguredDisablesEverything() {
    let (m, f) = pair(canCheck: true, configured: false)
    #expect(!m.canCheckNow); m.checkNow(); #expect(f.checkCount == 0)
    #expect(m.statusLine == "Updates aren't set up in this build.")
}
@Test func stateChangeRefreshesStatusLine() {
    let (m, f) = pair(); f.lastUpdateCheckDate = fixedDate; f.onStateChange?()
    #expect(m.statusLine.contains("last checked"))
}
```

- [ ] **Step 2: Run them and confirm they fail.** Use `-only-testing:GaugeTests/UpdateStatusFormatterTests -only-testing:GaugeTests/UpdatesModelTests`. Expected: build failure, missing types.
- [ ] **Step 3: Implement `UpdateStatusFormatter.statusLine`.**
  - `DateFormatter`'s relative formatting always measures from the real current day, so it can't take an injected `now`. Work out the day yourself: compare `lastChecked` with `now`, and with the day before `now`, using `calendar.isDate(_:inSameDayAs:)`.
    - Today: `String(localized: "today at \(time)")`.
    - Yesterday: `String(localized: "yesterday at \(time)")`.
    - Here `time` is `lastChecked.formatted(.dateTime.hour().minute())` with the given `calendar`, `locale` and time zone.
    - Any earlier day: a `DateFormatter` with `dateStyle = .medium`, `timeStyle = .short`, `formattingContext = .middleOfSentence` and the same calendar, locale and time zone. For en_GB that gives "1 Dec 2026 at 09:12".
  - Wrap the result in `String(localized: "Gauge \(version) · last checked \(when)")`. The nil case is `String(localized: "Gauge \(version) · never checked")`.
- [ ] **Step 4: Implement `UpdatesModel`.**
  - `init` sets `updater.onStateChange = { [weak self] in self?.refresh() }`.
  - `refresh()` re-reads the updater into stored properties: `automaticallyChecks`, `canCheckNow = isConfigured && updater.canCheckForUpdates`, and `statusLine`.
  - `automaticallyChecks.didSet` writes to the updater only when `isConfigured`.
  - `appVersion` comes from `CFBundleShortVersionString`. `AppDelegate` passes it; reuse the `—` fallback that AboutPane uses.
- [ ] **Step 5: Implement `UpdatesSettingsSection` to match the mock** (title "Updates"; two rows).

```swift
struct UpdatesSettingsSection: View {
    @Environment(UpdatesModel.self) private var model
    // body: SettingsGroup("Updates") {
    //   Toggle("Automatically check for updates", isOn: $model.automaticallyChecks).disabled(!model.isConfigured)
    //   LabeledContent { Button("Check Now", action: model.checkNow).disabled(!model.canCheckNow) }
    //     label: { Text(model.statusLine).foregroundStyle(.secondary) }
    // }  .onAppear { model.refresh() }
}
```

  - In `GeneralSettingsPane.body`, add `UpdatesSettingsSection()` as the last group, after the interval group, as in the mock.
  - In `AboutPane`'s second group, add `Button("Check for Updates…") { updates.checkNow() }.disabled(!updates.canCheckNow)` above Quit.
  - In `AppDelegate`, add `let updater = SparkleUpdater()` and `let updatesModel: UpdatesModel`, and call `updater.start()` after `sampler.start()`.
  - In `GaugeApp`, apply `.environment(appDelegate.updatesModel)` to `SettingsView(...)`.
- [ ] **Step 6: Run the tests and confirm they pass.** Run all `GaugeTests/Updates*` suites. Expected: `** TEST SUCCEEDED **`. Then `scripts/lint.sh`. Expected: exit 0.
- [ ] **Step 7: Verify by hand.** These checks are not automated.
  1. `defaults delete io.github.OWNER.gauge`, launch, then quit. `sudo lsof -i -a -c Gauge` shows nothing, and no prompt appears.
  2. Launch again. Sparkle's "Check for updates automatically?" prompt appears once. Answering it sets the Settings toggle to match.
  3. With the placeholder feed, the toggle and Check Now are disabled, and the row reads "Updates aren't set up in this build."
- [ ] **Step 8: Commit.** `git add App/Gauge/Updates App/GaugeTests/Updates App/Gauge/GeneralSettingsPane.swift App/Gauge/AboutPane.swift App/Gauge/AppDelegate.swift App/Gauge/GaugeApp.swift App/Gauge/Localizable.xcstrings` then `git commit -m "feat(updates): add the Updates settings section and Check for Updates"`.

#### Task 6.3: release.yml (unsigned .dmg plus a signed appcast) and docs

- [ ] **Step 1: Write `.github/workflows/release.yml`.**
  - `on: push: tags: ['v*']`, `permissions: contents: write`, `runs-on: xcode-27`, `timeout-minutes: 30`, `actions/checkout@v7`.
  - Steps, in this order, each failing fast with `set -euo pipefail`:
    1. **Version.** `VERSION="${GITHUB_REF_NAME#v}"`; require it to match `^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$`. `BUILD=${{ github.run_number }}`. This is `CFBundleVersion`, which is monotonic and is what Sparkle compares.
    2. **Placeholder guard.** Fail with `::error::` in either case:
       - `grep -q 'github.com/OWNER/' App/Gauge/Updates/UpdateConfiguration.swift`;
       - `/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' App/Gauge/Info.plist` equals `REPLACE_WITH_SPARKLE_PUBLIC_ED_KEY`.
    3. **Secret guard.** `env: SPARKLE_ED_PRIVATE_KEY: ${{ secrets.SPARKLE_ED_PRIVATE_KEY }}`; fail if it is empty. Never `echo` it, and never write it to disk outside a pipe.
    4. **Build.** `xcodebuild -project App/Gauge.xcodeproj -scheme Gauge -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build MARKETING_VERSION=$VERSION CURRENT_PROJECT_VERSION=$BUILD CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build`. The app is ad-hoc signed ("unsigned" per §12.2; arm64 requires an ad-hoc signature).
    5. **Check the bundle.**
       - `codesign --verify --deep --strict build/Build/Products/Release/Gauge.app`;
       - `test -d .../Gauge.app/Contents/Frameworks/Sparkle.framework`;
       - smoke launch: start `.../Contents/MacOS/Gauge &`, `sleep 5`, `kill -0 $!` must succeed, then `kill $!`. This catches Sparkle failing to load under the hardened runtime (Open question 2).
    6. **DMG.** `mkdir -p dmg dist && cp -R .../Gauge.app dmg/ && ln -s /Applications dmg/Applications && hdiutil create -volname Gauge -srcfolder dmg -fs HFS+ -format UDZO "dist/Gauge-$VERSION.dmg"`.
    7. **Sparkle tools.**
       - `gh release download 2.10.1 --repo sparkle-project/Sparkle --pattern 'Sparkle-2.10.1.tar.xz' --dir "$RUNNER_TEMP/sparkle"`, with `GH_TOKEN: ${{ github.token }}`.
       - `echo "1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27  Sparkle-2.10.1.tar.xz" | shasum -a 256 -c`, then `tar -xJf`.
       - Put the version and hash in workflow-level `env:` as `SPARKLE_VERSION` and `SPARKLE_SHA256` so a bump is one edit.
    8. **Appcast.**

```bash
printf '%s' "$SPARKLE_ED_PRIVATE_KEY" | "$RUNNER_TEMP/sparkle/bin/generate_appcast" --ed-key-file - \
  --download-url-prefix "https://github.com/${GITHUB_REPOSITORY}/releases/download/${GITHUB_REF_NAME}/" \
  --full-release-notes-url "https://github.com/${GITHUB_REPOSITORY}/releases/tag/${GITHUB_REF_NAME}" \
  --maximum-deltas 0 -o dist/appcast.xml dist
```

       - Then `grep -q 'sparkle:edSignature=' dist/appcast.xml` and `grep -q "sparkle:shortVersionString>$VERSION<" dist/appcast.xml`, or `sparkle:shortVersionString="$VERSION"` depending on the format 2.10.1 emits: check one real output and pin that pattern.
       - Signed feed: if `generate_appcast --help` in 2.10.1 lists feed signing, also assert the appcast's signature comment is present and add `SURequireSignedFeed` to Task 0's Info.plist list. If not, archive EdDSA signatures alone satisfy §12.2.
       - The download prefix uses `$GITHUB_REPOSITORY`, so the workflow has no OWNER placeholder.
    9. **Publish.** `gh release create "$GITHUB_REF_NAME" "dist/Gauge-$VERSION.dmg" dist/appcast.xml --title "Gauge $VERSION" --generate-notes`, plus `--prerelease` when `VERSION` contains `-`. Prereleases never become `latest`, so the feed doesn't serve them.
- [ ] **Step 2: Lint the workflow.** `actionlint .github/workflows/release.yml` (`brew install actionlint`). Expected: no output, exit 0.
- [ ] **Step 3: Write `docs/RELEASING.md`.** It covers:
  - (a) One-time setup:
    - Run `generate_keys` from the Sparkle 2.10.1 tarball. It stores the private key in the login Keychain.
    - `generate_keys -x private.key`, then `gh secret set SPARKLE_ED_PRIVATE_KEY < private.key`, then `rm -P private.key`.
    - Paste the printed public key into `SUPublicEDKey` in `App/Gauge/Info.plist`.
    - Replace `OWNER` in `UpdateConfiguration.feedURLString`, in `PRODUCT_BUNDLE_IDENTIFIER`, and in `AboutPane.sourceURL`.
  - (b) Releasing: update CHANGELOG, `git tag vX.Y.Z && git push --tags`.
  - (c) The private key never enters the repo, and a lost key means no further updates for existing installs, so back up the Keychain item.
  - (d) The feed is `releases/latest/download/appcast.xml`.
  - (e) Developer ID signing and notarization are a later, additive change (§12.2).
- [ ] **Step 4: Update `README.md`.**
  - Privacy paragraph: "The only network traffic is Sparkle's update check: Gauge asks on its second launch whether to check automatically, and you can change it in Settings → General → Updates. A check downloads `appcast.xml` from GitHub and sends no system profile."
  - Install paragraph: releases are an unsigned `.dmg` on GitHub Releases; the Privacy & Security approval steps stay as they are.
- [ ] **Step 5: Commit.** `git add .github/workflows/release.yml docs/RELEASING.md README.md` then `git commit -m "ci(release): build unsigned dmg and EdDSA-signed Sparkle appcast on tags"`.

#### Project changes done by Task 6 itself (Xcode project, Info.plist, test target)

> Ruling: Task 0 does not do these. Task 6 is the only task touching `App/` during the parallel phase, so it makes these edits as its own first step.

The project was generated once by XcodeGen 2.49 and `project.yml` is not committed. Regenerating it is therefore **not** an option: a new `project.yml` would have to reproduce every setting, and every object ID would change. Edit `App/Gauge.xcodeproj/project.pbxproj` **by hand**, which is the same edit Xcode's File ▸ Add Package Dependencies… makes. Use new 24-hex IDs (`uuidgen | tr -d - | cut -c1-24`).
1. **Sparkle package reference.** Add `XCRemoteSwiftPackageReference "Sparkle"` = `{ isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/sparkle-project/Sparkle"; requirement = { kind = upToNextMajorVersion; minimumVersion = 2.10.1; }; }`, and add its ID to `PBXProject.packageReferences`, next to the GaugeKit local reference.
2. **Product dependency.** Add `XCSwiftPackageProductDependency` `Sparkle` = `{ isa = XCSwiftPackageProductDependency; package = <ref from 1>; productName = Sparkle; }`. Unlike the local GaugeKit products, this one needs the `package =` line. Add its ID to target `Gauge`'s `packageProductDependencies`.
3. **Link it.** Add a `PBXBuildFile` `Sparkle in Frameworks` (`productRef = <id from 2>`) and add it to the `Frameworks` phase `0ADDE6C6F2FE50D02299A76C`. Xcode embeds and re-signs dynamic package frameworks into `Contents/Frameworks` by itself, so no Embed phase is needed. `LD_RUNPATH_SEARCH_PATHS` already has `@executable_path/../Frameworks`.
4. **Resolve and commit the lockfile.** Run `xcodebuild -resolvePackageDependencies -project App/Gauge.xcodeproj`, then commit the new `App/Gauge.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`. It pins Sparkle 2.10.1 and the GaugeKit dependencies. It isn't gitignored.
5. **Test target `GaugeTests`.**
   - It is a `com.apple.product-type.bundle.unit-test`, with a `PBXFileSystemSynchronizedRootGroup` for `App/GaugeTests/`, a target dependency on `Gauge`, and build settings `TEST_HOST = $(BUILT_PRODUCTS_DIR)/Gauge.app/Contents/MacOS/Gauge`, `BUNDLE_LOADER = $(TEST_HOST)`, `SWIFT_VERSION = 6.0`, `MACOSX_DEPLOYMENT_TARGET = 14.0`, `GENERATE_INFOPLIST_FILE = YES`, `PRODUCT_BUNDLE_IDENTIFIER = io.github.OWNER.gauge.tests`, `CODE_SIGN_IDENTITY = -`.
   - Add it to the shared scheme's `<Testables>`. Create `App/GaugeTests/.gitkeep`.
   - If hosted injection fails under the hardened runtime with ad-hoc signing, set `ENABLE_HARDENED_RUNTIME = NO` for **Debug** only.
6. **Check the edit.**
   - `plutil -lint App/Gauge.xcodeproj/project.pbxproj` reports OK;
   - `xcodebuild -list -project App/Gauge.xcodeproj` shows targets `Gauge` and `GaugeTests`;
   - the CI build command from ci.yml succeeds.
7. **`App/Gauge/Info.plist`** (excluded from synced membership, outside this task):
   - add `SUPublicEDKey` = `REPLACE_WITH_SPARKLE_PUBLIC_ED_KEY` and `SUVerifyUpdateBeforeExtraction` = `true`;
   - add `SURequireSignedFeed` = `true` only if Task 6.3 Step 1.8 confirms 2.10.1 signs feeds;
   - do **not** add `SUFeedURL`, `SUEnableAutomaticChecks` or `SUEnableSystemProfiling`.
8. **Package.swift: no change.** Sparkle is an app-target dependency, not a GaugeKit one. GaugeFeatures registry: no change.
9. **CHANGELOG.md `[Unreleased]`.** Add the line: "Added: Sparkle 2.10.1 update checks with consent on second launch; Settings → General → Updates; release workflow producing an unsigned .dmg and an EdDSA-signed appcast."

#### Review Focus
1. **Placeholder build** (OWNER feed or placeholder key). There are no requests and no "updater failed to start" alert, and the controls are disabled with an explanation. Pinned by `placeholderOwnerIsNotConfigured`, `placeholderKeyIsNotConfigured` and `unconfiguredDisablesEverything`. In release.yml, the placeholder guard stops a release that still has placeholders.
2. **First launch makes no request, and the prompt comes only on the second.** Pinned by `consentIsLeftToSparkle`, which checks that no `SUEnableAutomaticChecks` or `SUEnableSystemProfiling` is in Info.plist, and by the `lsof` check in 6.2 Step 7.
3. **Check Now pressed during a check, or pressed twice.** It is disabled while Sparkle can't check, and the updater is not called a second time. Pinned by `checkNowDisabledWhileChecking`.
4. **The check fails** (offline, feed 404 before the first release, bad signature). Sparkle shows its own alert once; we log the error at `.public` and refresh the status line, and show no second alert. Pinned by `stateChangeRefreshesStatusLine`. The fake fires `onStateChange` after a cycle that ends in an error.
5. **The status line.** It reads "never checked" before any check, and gives a correct "today" or "yesterday" across midnight in any time zone. Pinned by `neverChecked`, `checkedToday`, `checkedYesterday` and `checkedEarlier`, all with a fixed calendar and locale.

#### Open questions
1. **File ownership in App/.**
   - Wiring the updater requires edits outside `App/Gauge/Updates/**` and the General section: `AppDelegate.swift` (own and start it), `GaugeApp.swift` (one `.environment` line) and `AboutPane.swift` ("Check for Updates…", required by native-ui §5.4). There is also `Localizable.xcstrings`.
   - **Recommend:** let Task 6 own these four edits. No feature task touches `App/`.
   - The exception is the Sensors task's temperature-unit picker in `GeneralSettingsPane`. If that is planned, have it land after Task 6, or have Task 0 add the row.
2. **Hardened runtime with an ad-hoc signature and an embedded Sparkle.framework.** Library validation may refuse to load a framework when neither binary has a Team ID.
   - **Recommend:** keep `ENABLE_HARDENED_RUNTIME = YES`, and let the release smoke launch (6.3 Step 1.5) and the local Release run decide.
   - If Sparkle fails to load, Task 0 adds `com.apple.security.cs.disable-library-validation = true` to `Gauge.entitlements` until Developer ID signing arrives. Record that in docs/RELEASING.md as something to remove then.
3. **Build number source.** `CFBundleVersion` is set from `github.run_number`. That is monotonic, but it restarts if the workflow file is renamed or recreated.
   - **Recommend:** accept it for v1, and document "never rename release.yml" in RELEASING.md. The alternative, `git rev-list --count HEAD`, needs a full-depth checkout.

---

### Task 7: Integration

**Files:**
- `CHANGELOG.md`
- `docs/ARCHITECTURE.md`: settings keys, features list, and the order in which the features are registered
- `README.md`: features list
- `docs/SENSOR_LABELS.md`, only if Task 2 didn't create it
- Any fixes needed in `App/`

- [ ] **Step 0:** Remove the temporary `where feature.isAvailable` scope from `FeatureRegistryTests.everyFeatureHasItemsWithStyles` (added in Task 0 for the stubs).
- [ ] **Step 1:** Run the full `swift test`, `scripts/lint.sh` and xcodebuild on the combined branch. Expected: all green.
- [ ] **Step 2:** Add the CHANGELOG `[Unreleased]` lines collected from every task's "Task 0 needs". Update ARCHITECTURE's settings keys (`sensors.*`, `network.*`, `disk.*`, `battery.*`) and README's feature list.
- [ ] **Step 3:** On-screen check with the /private/tmp/gauge-dd build, in light and dark mode:
  - every dropdown against native-ui §5.2;
  - every menu bar style for each item;
  - every Settings item page, with the 14/14/16/14 pt spacing;
  - the °C/°F switch;
  - Disk off by default.
- [ ] **Step 4:** Commit `docs: integrate Plan 2 features`.
