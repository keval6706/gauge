# Gauge Native UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the generic form-style dropdown and settings with the first-party-looking UI in the native UI spec: Control Center–style dropdown tiles, five single-colour menu bar styles chosen per item, and a System Settings window with picture-tile style pickers and a live preview — built as shared `GaugeUI` parts that CPU uses now and Plan 2's features reuse.

**Architecture:** `GaugeUI` gains two families of shared parts: a menu bar family (`MenuBarReading` → `MenuBarLabel`, which renders any of the five styles, owns single-colour/warning/steady-width rules) and a dropdown family (header, tile, charts, legend, process row, menu-item row, container). Features stop drawing their own menu bar labels: a `MenuBarItem` now supplies a `MenuBarReading`, so the status bar, the style tiles and the preview strip all render the same `MenuBarLabel`. CPU is rebuilt on these parts; the app's popover and Settings window are rebuilt around them.

**Tech Stack:** Swift 6 (strict concurrency), SwiftUI + AppKit (`NSStatusItem`, `NSPopover`), Swift Charts, Swift Testing, sysctl (Darwin) for chip topology.

**Spec:** `docs/specs/2026-12-07-native-ui-design.md` (extends `docs/specs/2026-12-07-menubar-monitor-design.md` §7). Spec status was "Draft"; the user chose every direction in it (§8) and on 2026-12-07 asked to keep going with it.

**Branch:** `feat/foundation` only — no new branches, no worktrees, no push (user: push only when the entire app is ready).

## Global Constraints

- All Plan 1 global constraints still bind: macOS 14+, Apple Silicon only, Swift 6 language mode, `swift-tools-version: 6.2`, standard SwiftUI/AppKit controls, SF Symbols, system fonts/colours/materials, Swift Charts for graphs, prefer standard well-maintained APIs over hand-written code, `///` docs on every public symbol (`missing_docs` lint), user-facing strings in each package module's String Catalog with `bundle: .module`, `scripts/lint.sh` clean, no network.
- Anti-goals (spec §2): no gradients on controls, glows, custom fonts, card shadows inside the popover, emoji; no colourful menu bar; nothing that copies another app's layouts, wording or visuals; no popover bigger than its content.
- Popovers stay `NSPopover` hosting SwiftUI (spec §3).
- macOS 14 has no SwiftUI Liquid Glass API: tiles use a semantic fill (`.fill.quaternary`) on the popover's own material.
- Menu bar: everything renders in the menu bar's foreground colour (template-style); the only exception is system red past the item's warning threshold (spec §5.3).
- Menu bar numbers use monospaced digits in a fixed-width slot sized for the item's widest expected text (spec §5.3 "Steady width").
- Dropdown colour-per-meaning (spec §5.1 table) — exact system colours: CPU user / memory app / network download / generic capacity `.blue`; CPU system / network upload `.red`; efficiency cores `.cyan`; memory pressure / battery / disk read `.green`; temperature / disk write / wired memory `.orange`; compressed memory `.purple`. No custom hex colours.
- Tile geometry (spec §5.1): ≈10 pt continuous corner radius, quaternary fill, 10 pt horizontal inset, 8 pt gap between tiles, 10–12 pt inner padding, no shadows, no borders. Popover width 320 pt; height fits content, capped at the screen's visible height, after which detail tiles scroll.
- Header: feature name `.headline`; context line `.caption` `.secondary`; headline value ≈26 pt `.light` monospaced digits with the unit smaller and `.secondary`.
- Persisted raw values never change: `MenuBarStyle.value` keeps raw value `"value"` (it becomes "Symbol & Value"); existing keys `item.<id>.enabled` / `item.<id>.style` keep working.
- Everything adapts to light/dark, accent colour, Increase Contrast, Reduce Transparency and Reduce Motion (use system colours/materials; any animation is skipped when `accessibilityReduceMotion` is on).

## Review Focus

1. Menu bar width jitter — CPU going "5%" → "100%" → "—" must not change the status item's width (test: `MenuBarLabel` slot width is computed from the reading's `widestValueText`, Task 2).
2. Warning threshold edges — exactly at threshold, warning disabled, and no current value: red only when enabled and the value is at or past the threshold; never red while unavailable (test: `WarningRule.isTriggered`, Task 1).
3. Unknown chip topology — `sysctl` perf-level keys missing or zero (future chip, VM): header still shows the chip name (or "Apple Silicon"), cores render as one ungrouped set, no crash (test: `CPUTopology.parse`, Task 4).
4. Small screens and many cores — popover never exceeds the screen's visible height; detail tiles scroll (test: `DropdownContainer.maxHeight(forVisibleHeight:)`, Task 3; manual check Task 7).
5. Settings migrating from Plan 1 builds — stored style raw values `value/graph/ring/bar` still resolve; unknown raw values fall back to the item default; missing `showValue`/warning keys use the item's defaults (tests: Task 1).

---

### Task 1: GaugeCore — five styles, per-item display options and warning rules

**Files:**
- Modify: `Packages/GaugeKit/Sources/GaugeCore/MenuBarStyle.swift`, `Packages/GaugeKit/Sources/GaugeCore/SettingsStore.swift`
- Create: `Packages/GaugeKit/Sources/GaugeCore/WarningRule.swift`
- Test: `Packages/GaugeKit/Tests/GaugeCoreTests/MenuBarStyleTests.swift`, `.../WarningRuleTests.swift`, `.../SettingsStoreTests.swift`

**Interfaces:**
- Produces:
  - `MenuBarStyle` cases in this order: `value` (raw `"value"`, shown as "Symbol & Value"), `labelValue` (raw `"labelValue"`), `graph`, `ring`, `bar`. `public var showsOptionalValue: Bool` — true for `graph`, `ring`, `bar`.
  - `public struct WarningRule: Sendable, Equatable { public enum Comparison: String, Sendable { case above, below }; public let comparison: Comparison; public let range: ClosedRange<Double>; public let step: Double; public let defaultThreshold: Double; public let defaultEnabled: Bool; public init(comparison:range:step:defaultThreshold:defaultEnabled:); public func isTriggered(value: Double?, threshold: Double, enabled: Bool) -> Bool }` — `above`: `value >= threshold`; `below`: `value <= threshold`; `nil` value or `enabled == false` → false. Threshold is clamped into `range`.
  - `SettingsStore`: `showValue(itemID:) -> Bool` (default false) / `setShowValue(_:itemID:)` key `item.<id>.showValue`; `warningEnabled(itemID:default:) -> Bool` / `setWarningEnabled(_:itemID:)` key `item.<id>.warning.enabled`; `warningThreshold(itemID:rule:) -> Double` (missing → `rule.defaultThreshold`, stored value clamped to `rule.range`) / `setWarningThreshold(_:itemID:)` key `item.<id>.warning.threshold`.

- [ ] **Step 1: Write failing tests**
```swift
@Test func rawValuesStayStable() {
    #expect(MenuBarStyle.allCases.map(\.rawValue) == ["value", "labelValue", "graph", "ring", "bar"])
    #expect(MenuBarStyle(rawValue: "value") == .value)
    #expect(MenuBarStyle.allCases.filter(\.showsOptionalValue) == [.graph, .ring, .bar])
}
@Test func aboveRuleIsInclusiveAndIgnoresMissingValues() {
    let rule = WarningRule(comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: false)
    #expect(rule.isTriggered(value: 0.9, threshold: 0.9, enabled: true))
    #expect(!rule.isTriggered(value: 0.89, threshold: 0.9, enabled: true))
    #expect(!rule.isTriggered(value: 0.99, threshold: 0.9, enabled: false))
    #expect(!rule.isTriggered(value: nil, threshold: 0.9, enabled: true))
}
@Test func belowRuleIsInclusive() {
    let rule = WarningRule(comparison: .below, range: 0.05...0.5, step: 0.05, defaultThreshold: 0.2, defaultEnabled: true)
    #expect(rule.isTriggered(value: 0.2, threshold: 0.2, enabled: true))
    #expect(!rule.isTriggered(value: 0.21, threshold: 0.2, enabled: true))
}
@MainActor @Test func displayOptionsDefaultAndRoundTrip() throws {
    let d = try #require(UserDefaults(suiteName: "test.\(UUID())")); let s = SettingsStore(defaults: d)
    let rule = WarningRule(comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: false)
    #expect(!s.showValue(itemID: "cpu")); s.setShowValue(true, itemID: "cpu"); #expect(s.showValue(itemID: "cpu"))
    #expect(!s.warningEnabled(itemID: "cpu", default: false))
    #expect(s.warningThreshold(itemID: "cpu", rule: rule) == 0.9)
    s.setWarningThreshold(3, itemID: "cpu"); #expect(s.warningThreshold(itemID: "cpu", rule: rule) == 1)
    d.set("graph", forKey: "item.cpu.style"); #expect(s.style(itemID: "cpu", default: .value) == .graph)
}
```
(Add the usual `removePersistentDomain` cleanup used by the existing SettingsStore tests.)
- [ ] **Step 2:** `swift test --package-path Packages/GaugeKit --filter GaugeCoreTests` → FAIL (missing symbols).
- [ ] **Step 3:** Implement as specified, with `///` docs.
- [ ] **Step 4:** Run full package suite → PASS. `MenuBarStyle.displayName` (App) and any `switch` over the style must still compile: add `labelValue` handling to existing switches by rendering it like `.value` for now (Task 2 replaces those switches).
- [ ] **Step 5:** `git commit -m "feat(core): add label-and-value style, display options and warning rules"`

### Task 2: GaugeUI — `MenuBarLabel`, one renderer for every style

**Files:**
- Create: `Packages/GaugeKit/Sources/GaugeUI/MenuBar/MenuBarReading.swift`, `.../MenuBar/MenuBarLabel.swift`, `.../MenuBar/MenuBarOptions.swift`
- Move + modify: `GaugeUI/MeterViews.swift` → `GaugeUI/MenuBar/MeterViews.swift`; `GaugeUI/Sparkline.swift` → `GaugeUI/MenuBar/Sparkline.swift`
- Modify: `GaugeUI/MenuBarItem.swift`, `CPUFeature/CPUMonitor.swift`, `App/Gauge/StatusBarController.swift`, `App/Gauge/FeatureSettingsPane.swift` (style names), `Packages/GaugeKit/Sources/GaugeUI/Resources/Localizable.xcstrings`
- Delete: `CPUFeature/Views/CPUMenuBarLabel.swift`
- Test: `Tests/GaugeUITests/MenuBarLabelTests.swift`, `.../MenuBarItemTests.swift`

**Interfaces:**
- Consumes: Task 1 (`MenuBarStyle`, `WarningRule`, `SettingsStore` display options).
- Produces:
  - `public struct MenuBarReading: Sendable, Equatable { public var valueText: String?; public var fraction: Double?; public var history: [Double]; public var historyRange: ClosedRange<Double>; public var warningValue: Double?; public init(valueText:fraction:history:historyRange:warningValue:) }` — `valueText == nil` means unavailable (renders "—", meters/graph dimmed per the Plan 1 rule). `warningValue` is the number compared with the item's `WarningRule` (CPU: the fraction).
  - `public struct MenuBarOptions: Sendable, Equatable { public var style: MenuBarStyle; public var showValue: Bool; public var warningEnabled: Bool; public var warningThreshold: Double }` plus `public extension MenuBarItem { func options(in settings: SettingsStore) -> MenuBarOptions }` (replaces `storedStyle(in:)`; keep `resolvedStyle`).
  - `MenuBarItem` becomes: `id`, `title: LocalizedStringResource`, `caption: LocalizedStringResource` (the tiny label for `labelValue`, e.g. "CPU"), `symbolName: String`, `tint: Color` (sidebar tile colour only — never used in the menu bar), `defaultEnabled`, `supportedStyles` (default `MenuBarStyle.allCases`; empty → `[.value]`), `widestValueText: String` (e.g. `"100%"`), `warningRule: WarningRule?`, `reading: @MainActor () -> MenuBarReading`. The old `label` closure is removed.
  - `public struct MenuBarLabel: View { public init(item: MenuBarItem, reading: MenuBarReading, options: MenuBarOptions) }` — renders:
    - `.value`: SF Symbol (`.imageScale(.small)`) + value text.
    - `.labelValue`: caption over value, two lines, ~9 pt (`.system(size: 9)` caption weight medium, value `.system(size: 9, weight: .semibold)`), both monospaced digits.
    - `.graph`: `Sparkline` ~34×16 pt; `.ring`: `MeterRing` 16 pt; `.bar`: `MeterBar` thin vertical capacity bar 16 pt tall — each followed by the value text only when `options.showValue`.
    - Single colour: foreground `.primary`; meters and sparkline use the foreground style, not accent; when `item.warningRule?.isTriggered(value: reading.warningValue, threshold: options.warningThreshold, enabled: options.warningEnabled) == true`, value text and meters use `.red`.
    - Steady width: the value text sits in a slot whose width is that of `widestValueText` rendered in the same font (hidden overlay/`ZStack` sizing — no hard-coded points).
    - Accessibility: one element, label = `item.title`, value = `valueText ?? "—"`.
  - `nonisolated static func showsValueText(style: MenuBarStyle, showValue: Bool) -> Bool` on `MenuBarLabel` (true for `value`, `labelValue`; `showValue` for others).
  - `MenuBarStyle` display names move to GaugeUI as `public var displayName: LocalizedStringResource` ("Symbol & Value", "Label & Value", "Graph", "Ring", "Bar") in GaugeUI's String Catalog; the App's copy is deleted.
  - `MeterRing` / `MeterBar` gain `isWarning: Bool` and drop `.tint(.accentColor)`: tint `.primary`, or `.red` when warning. `MeterBar` becomes vertical (`Gauge` `.accessoryLinearCapacity` rotated is NOT allowed — use a native `Gauge` style or `ProgressView`; if neither renders vertically, use a `Capsule` fill driven by the fraction and say so in the report).
  - CPU supplies `MenuBarItem(id: "cpu", title: "CPU", caption: "CPU", symbolName: "cpu", tint: .blue, defaultEnabled: true, widestValueText: "100%", warningRule: WarningRule(comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: false), reading: { … })` built from `model.displayedLoad` and `model.history`.
  - `StatusBarController` renders `MenuBarLabel(item:reading:options:)` for each item, reading options via `item.options(in: settings)`.

- [ ] **Step 1: Write failing tests**
```swift
@Test func valueTextVisibilityPerStyle() {
    #expect(MenuBarLabel.showsValueText(style: .value, showValue: false))
    #expect(MenuBarLabel.showsValueText(style: .labelValue, showValue: false))
    #expect(!MenuBarLabel.showsValueText(style: .ring, showValue: false))
    #expect(MenuBarLabel.showsValueText(style: .ring, showValue: true))
}
@MainActor @Test func itemsOfferAllStylesByDefault() {
    let item = MenuBarItem.fixture()   // test helper building an item with defaults
    #expect(item.supportedStyles == MenuBarStyle.allCases)
    #expect(item.resolvedStyle(nil) == .value)
}
@MainActor @Test func optionsComeFromSettingsWithItemDefaults() throws {
    let d = try #require(UserDefaults(suiteName: "test.\(UUID())")); let s = SettingsStore(defaults: d)
    let item = MenuBarItem.fixture(warningRule: WarningRule(comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: true))
    let o = item.options(in: s)
    #expect(o == MenuBarOptions(style: .value, showValue: false, warningEnabled: true, warningThreshold: 0.9))
    d.set("bogus", forKey: "item.\(item.id).style"); #expect(item.options(in: s).style == .value)
}
```
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement; migrate CPU and `StatusBarController`; delete `CPUMenuBarLabel.swift` and the CPU-local `dimmedWhenUnavailable` if `MenuBarLabel` now owns the rule (move it into GaugeUI as an internal modifier and keep using it from CPU's detail view if still needed — make it `public` then, documented).
- [ ] **Step 4:** Full package suite + `scripts/lint.sh` + Task 9 `xcodebuild` → PASS, no warnings.
- [ ] **Step 5:** `git commit -m "feat(ui): render every menu bar style through one single-colour label"`

### Task 3: GaugeUI — dropdown building blocks

**Files:**
- Create in `Packages/GaugeKit/Sources/GaugeUI/Dropdown/`: `DropdownContainer.swift`, `DropdownHeader.swift`, `Tile.swift`, `LegendRow.swift`, `HistoryChart.swift`, `MirroredChart.swift`, `ProcessRow.swift`, `MenuItemRow.swift`, `DropdownMenuItem.swift`, `GaugeColor.swift`
- Modify: `GaugeUI/Feature.swift` (add `menuItems`), GaugeUI String Catalog
- Test: `Tests/GaugeUITests/DropdownTests.swift`

**Interfaces:**
- Produces (all `public`, documented, standard SwiftUI/Swift Charts only):
  - `GaugeColor` — `static let` members mapping the spec §5.1 table: `userLoad = Color.blue`, `systemLoad = .red`, `efficiencyCores = .cyan`, `capacity = .blue`, `download = .blue`, `upload = .red`, `memoryApp = .blue`, `memoryPressure = .green`, `battery = .green`, `diskRead = .green`, `temperature = .orange`, `diskWrite = .orange`, `memoryWired = .orange`, `memoryCompressed = .purple`.
  - `DropdownContainer<Header: View, Body: View>(header:content:)` — fixed width 320 pt; header pinned; tiles in a `ScrollView` that only scrolls when taller than `maxHeight`; `nonisolated static func maxHeight(forVisibleHeight: CGFloat) -> CGFloat` = visible height − 80 pt (room for menu bar + arrow + menu items), never below 200.
  - `DropdownHeader(title: LocalizedStringResource, context: String?, value: String?, unit: String?)` — "—" when `value == nil`. Variant `DropdownHeader(title:context:values: [(symbol: String, value: String)])` for stacked values (Network in Plan 2).
  - `Tile<Content: View>(title: LocalizedStringResource?, qualifier: String? = nil, content:)` — geometry from Global Constraints; title in `.caption` semibold `.secondary` (small-caps style via `.textCase(.uppercase)` is NOT used — spec says "small caps-style caption": use `.font(.caption.smallCaps())`… if unavailable on macOS 14, use `.caption` semibold and note it).
  - `LegendRow(items: [LegendItem])`, `LegendItem(color: Color, label: LocalizedStringResource, value: String)`.
  - `HistoryChart(series: [ChartSeries], range: ClosedRange<Double>, stacked: Bool)` — Swift Charts area + line, ~60 pt tall; `ChartSeries(id: String, color: Color, values: [Double])`; `nonisolated static func stackedPoints(_ series: [ChartSeries]) -> [StackedPoint]` (`StackedPoint(series:index:lower:upper:)`, cumulative per index, series of unequal length aligned to the newest sample).
  - `MirroredChart(up: ChartSeries, down: ChartSeries, range: ClosedRange<Double>)` — `up` above a centre line, `down` mirrored below; `nonisolated static func mirroredValues(_ values: [Double]) -> [Double]` (negates).
  - `ProcessRow(pid: Int32, name: String, value: String)` — app icon 18 pt from `NSRunningApplication(processIdentifier:)?.icon`, else `NSWorkspace.shared.icon(for: .unixExecutable)`; name leading, value trailing monospaced `.secondary`. Icon lookup is cached per pid inside a small `@MainActor` cache type (`ProcessIconCache`) so scrolling/ticks don't re-query.
  - `DropdownMenuItem: Identifiable { id: String; title: LocalizedStringResource; shortcut: KeyboardShortcut?; action: @MainActor () -> Void }`.
  - `MenuItemRow(item: DropdownMenuItem, dismiss: @MainActor () -> Void)` — full-width row, menu-style hover highlight (accent background `Color.accentColor`, white text), shortcut glyphs trailing `.secondary`; click runs the action then `dismiss()`; the shortcut is also bound via `.keyboardShortcut`.
  - `Feature` gains `var menuItems: [DropdownMenuItem] { get }` with a documented protocol-extension default of `[]`.

- [ ] **Step 1: Write failing tests**
```swift
@Test func stackedPointsAccumulateAndAlignNewest() {
    let user = ChartSeries(id: "user", color: .blue, values: [0.1, 0.2, 0.3])
    let sys = ChartSeries(id: "system", color: .red, values: [0.05, 0.1])
    let pts = HistoryChart.stackedPoints([user, sys])
    let last = pts.filter { $0.index == 2 }
    #expect(last.map(\.upper) == [0.3, 0.4])          // user, then system stacked on it
    #expect(pts.filter { $0.series == "system" }.map(\.index) == [1, 2])
}
@Test func mirroredValuesNegate() { #expect(MirroredChart.mirroredValues([1, 0, 2]) == [-1, 0, -2]) }
@Test func containerHeightCap() {
    #expect(DropdownContainer<EmptyView, EmptyView>.maxHeight(forVisibleHeight: 1000) == 920)
    #expect(DropdownContainer<EmptyView, EmptyView>.maxHeight(forVisibleHeight: 150) == 200)
}
```
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement. Add SwiftUI `#Preview`s for each part (light + dark) so contributors can see them in Xcode.
- [ ] **Step 4:** Full suite + lint → PASS.
- [ ] **Step 5:** `git commit -m "feat(ui): add shared dropdown building blocks"`

### Task 4: Chip topology and CPU history for the new dropdown

**Files:**
- Create: `Packages/GaugeKit/Sources/SystemKit/Mach/CPUTopology.swift`
- Modify: `CPUFeature/Model/CPUModel.swift`
- Test: `Tests/SystemKitTests/CPUTopologyTests.swift`, `Tests/CPUFeatureTests/CPUModelTests.swift`

**Interfaces:**
- Produces:
  - `public struct CPUTopology: Sendable, Equatable { public let chipName: String; public let performanceCores: Int; public let efficiencyCores: Int; public init(chipName:performanceCores:efficiencyCores:); public static func current() -> CPUTopology; static func parse(brand: String?, perfLevel0: Int?, perfLevel1: Int?, logicalFallback: Int) -> CPUTopology }` — reads `machdep.cpu.brand_string`, `hw.perflevel0.physicalcpu`, `hw.perflevel1.physicalcpu` with `sysctlbyname`. Missing brand → `"Apple Silicon"`; missing/zero perf levels → `performanceCores = logicalFallback` (`current()` passes `hw.logicalcpu`) and `efficiencyCores = 0`. `public var coreCount: Int`. `public func coreKind(atIndex: Int) -> CoreKind` (`enum CoreKind { case performance, efficiency }`): on Apple Silicon the kernel numbers efficiency cores first (indices `0..<efficiencyCores`), performance after — state this in the doc comment and cover it with a test of `coreKind` only (not of the kernel).
  - `CPUModel` gains `public private(set) var loadHistory: RingBuffer<CPULoad>` (same capacity as `history`; `history` stays for the menu bar) and `public let topology: CPUTopology` (injected via `init(reader:topology:historyCapacity:)`, default `.current()`).

- [ ] **Step 1: Write failing tests**
```swift
@Test func parsesKnownChip() {
    let t = CPUTopology.parse(brand: "Apple M4 Max", perfLevel0: 10, perfLevel1: 4, logicalFallback: 14)
    #expect(t == CPUTopology(chipName: "Apple M4 Max", performanceCores: 10, efficiencyCores: 4))
    #expect(t.coreKind(atIndex: 0) == .efficiency); #expect(t.coreKind(atIndex: 4) == .performance)
}
@Test func unknownTopologyFallsBack() {
    let t = CPUTopology.parse(brand: nil, perfLevel0: nil, perfLevel1: nil, logicalFallback: 8)
    #expect(t.chipName == "Apple Silicon"); #expect(t.performanceCores == 8); #expect(t.efficiencyCores == 0)
    #expect(t.coreKind(atIndex: 7) == .performance)
}
@Test(.tags(.hardware), .enabled(if: !skipHardware)) func currentMatchesCoreTicks() throws {
    #expect(CPUTopology.current().coreCount == try HostCPU.perCoreTicks().count)
}
@MainActor @Test func loadHistoryKeepsUserAndSystem() async { /* FakeCPUReader: two snapshots → loadHistory.last?.user / .system equal the computed load */ }
```
(Signature note: `parse(brand:perfLevel0:perfLevel1:logicalFallback:)` — the fallback count is a parameter so the test needs no sysctl.)
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement (`sysctlbyname` is the standard Darwin API; no hand parsing of command output).
- [ ] **Step 4:** Full suite → PASS.
- [ ] **Step 5:** `git commit -m "feat(cpu): add chip topology and user/system history"`

### Task 5: CPU dropdown, CPU settings and menu items

**Files:**
- Rewrite: `CPUFeature/Views/CPUDetailView.swift`
- Create: `CPUFeature/Views/CPUCoresTile.swift`, `CPUFeature/Views/CPUProcessesTile.swift`, `CPUFeature/Views/CPUSettingsView.swift`, `CPUFeature/CPUPreferences.swift`
- Modify: `CPUFeature/CPUMonitor.swift`, CPUFeature String Catalog
- Test: `Tests/CPUFeatureTests/CPUPreferencesTests.swift`, `Tests/CPUFeatureTests/CPUMonitorTests.swift`

**Interfaces:**
- Consumes: Tasks 2–4.
- Produces:
  - Dropdown (spec §5.1/§5.2 CPU row): `DropdownHeader(title: "CPU", context: "<chipName> · <N> cores", value: <total %>, unit: nil)`; graph `Tile` with `HistoryChart(series: [user (GaugeColor.userLoad), system (GaugeColor.systemLoad)], range: 0...1, stacked: true)` and `LegendRow` System / User / Idle with live percentages; `CPUCoresTile` — one Swift Charts `BarMark` chart, performance group then efficiency group (efficiency bars `GaugeColor.efficiencyCores`, performance `GaugeColor.userLoad`), small gap between groups, qualifier "Performance · Efficiency" (just "Cores" when `efficiencyCores == 0`); `CPUProcessesTile` — `ProcessRow`s for the top N, values may exceed 100%, keeps the Plan 1 footer "Processes of other users and the system aren't shown." The fixed 320×480 frame is removed (the container owns width/height).
  - `CPUPreferences` (`@MainActor @Observable`, backed by `UserDefaults` injected for tests): `showCores: Bool` (default true, key `cpu.showCores`), `topProcessCount: Int` (allowed 0, 3, 5, 10; default 5; key `cpu.topProcessCount`; 0 hides the tile and stops process sampling).
  - `CPUSettingsView` — the feature's `settingsView`: a `Section("Dropdown")` with Toggle "Show cores" and Picker "Top processes" (None/3/5/10).
  - `CPUMonitor.menuItems = [DropdownMenuItem(id: "activityMonitor", title: "Open Activity Monitor…", shortcut: nil) { open com.apple.ActivityMonitor via NSWorkspace.shared.urlForApplication(withBundleIdentifier:) + openApplication(at:configuration:) }]`.
  - `CPUMonitor.detailDidOpen()` samples processes only when `topProcessCount > 0`.

- [ ] **Step 1: Write failing tests**
```swift
@MainActor @Test func preferencesDefaultsAndValidation() throws {
    let d = try #require(UserDefaults(suiteName: "test.\(UUID())")); let p = CPUPreferences(defaults: d)
    #expect(p.showCores); #expect(p.topProcessCount == 5)
    d.set(7, forKey: "cpu.topProcessCount"); #expect(CPUPreferences(defaults: d).topProcessCount == 5)
}
@MainActor @Test func noProcessSamplingWhenTileHidden() async throws {
    // CPUMonitor with FakeCPUReader and topProcessCount = 0: detailDidOpen() → reader never asked for processes
}
@MainActor @Test func offersActivityMonitorMenuItem() { #expect(CPUMonitor().menuItems.map(\.id) == ["activityMonitor"]) }
```
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement; add `#Preview`s for the dropdown with a fake model (light/dark, 14 cores, 4 cores with no efficiency group, unavailable).
- [ ] **Step 4:** Full suite + lint + `xcodebuild` → PASS.
- [ ] **Step 5:** `git commit -m "feat(cpu): rebuild the CPU dropdown on shared tiles"`

### Task 6: Popover shell — fit to content, feature menu items, Settings and Quit shortcuts

**Files:**
- Modify: `App/Gauge/PopoverContent.swift`, `App/Gauge/StatusBarController.swift`
- Test: manual (App target has no tests by Plan 1 ruling); pure helpers go in GaugeUI with tests if any are needed.

**Interfaces:**
- Consumes: `Feature.menuItems`, `MenuItemRow`, `DropdownContainer.maxHeight`.
- Produces:
  - Popover body = feature `detailView`, then a hairline `Divider`, then `MenuItemRow`s for `feature.menuItems`, then the app's own `DropdownMenuItem(id: "settings", title: "Gauge Settings…", shortcut: KeyboardShortcut(",", modifiers: .command))` routed through `SettingsActivation`. The Settings/Quit button footer is removed.
  - ⌘Q quits while the popover is focused (hidden zero-size `Button` with `.keyboardShortcut("q")` calling `NSApp.terminate(nil)`), Quit is otherwise in Settings → About (Task 7).
  - Height fits content: `NSHostingController.sizingOptions = .preferredContentSize`; the detail view is capped with `DropdownContainer.maxHeight(forVisibleHeight:)` using the status item's screen `visibleFrame.height`.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** `xcodebuild` (Plan 1 Task 9 command) → BUILD SUCCEEDED, no warnings; `scripts/lint.sh` → clean.
- [ ] **Step 3:** Launch the built app and verify manually (or with computer use if granted): popover is 320 pt wide and only as tall as its content; on a short screen it caps and the tiles scroll; "Open Activity Monitor…" opens it and closes the popover; "Gauge Settings…" and ⌘, open Settings in front; ⌘Q quits. Record results in the report.
- [ ] **Step 4:** `git commit -m "feat(app): fit popovers to content and add dropdown menu items"`

### Task 7: Settings window — item rows, picture-tile style picker, live preview, About

**Files:**
- Modify: `App/Gauge/SettingsView.swift`, `App/Gauge/FeatureSettingsPane.swift` → rename to `App/Gauge/ItemSettingsPane.swift`, `App/Gauge/SettingsModel.swift`, `App/Gauge/Localizable.xcstrings`
- Create: `App/Gauge/StylePicker.swift`, `App/Gauge/MenuBarPreview.swift`, `App/Gauge/SidebarIcon.swift`, `App/Gauge/AboutPane.swift`
- Test: pure selection/ordering helpers in `SettingsModel` are exercised manually (App target); anything generic belongs in GaugeUI with tests.

**Interfaces:**
- Consumes: Tasks 1–3 (`MenuBarItem` fields, `MenuBarLabel`, `MenuBarOptions`, `SettingsStore` display options), `Feature.settingsView`.
- Produces:
  - Sidebar: `General`; section "Menu Bar Items" with one row per **menu bar item** across all available features (`SidebarIcon(symbolName:tint:)` — white SF Symbol on a rounded-square filled with `item.tint`, sized like System Settings rows), trailing "Off" in `.secondary` when disabled (no in-row switches); section "About" with `About Gauge`. Sidebar toggle stays removed.
  - Item page (`ItemSettingsPane`), grouped `Form`:
    1. Header group: large `SidebarIcon`, title "Show in Menu Bar", one-line description (from a new `MenuBarItem.summary: LocalizedStringResource`, added in this task with a default of `""` — CPU: "Total processor load across all cores."), trailing switch.
    2. "Menu Bar Style" group: `MenuBarPreview` — a miniature menu bar strip (`.bar` material, menu bar height) showing this item's `MenuBarLabel` in the chosen style with neighbouring generic SF Symbols dimmed; updates immediately. `StylePicker` — one picture tile per supported style rendering the real `MenuBarLabel` for that style at menu bar size inside a rounded tile, name underneath, selected tile ringed in the accent colour (like System Settings → Appearance). Spacing inside this group is explicit, not left to default `Form` row insets (user, 2026-12-07; mockup `.superpowers/brainstorm/42761-1796640696/content/full-app.html`): the preview strip has 14 pt above it and 14 pt left/right; 16 pt between the strip's bottom and the style-tile row; the tile row has 14 pt left/right and 14 pt below before the next row ("Show value next to…" or the warning row). Implement as one `Form` row containing strip + tiles with these paddings (zero its default insets with `.listRowInsets(EdgeInsets())`), named constants in `StylePicker`/`MenuBarPreview`. Same on every item page and on both system looks (Liquid Glass on macOS 26+, classic on 14–15) — no OS-specific spacing. Toggle "Show value next to graph/meter" shown when `style.showsOptionalValue`. When the item has a `warningRule`: Toggle "Highlight in red" + `Slider` over `rule.range` with `rule.step` and the threshold value shown (formatted per item: CPU percent), labelled "above"/"below" per `rule.comparison`.
    3. "Dropdown" group: the feature's `settingsView` (CPU: Task 5 view).
  - `AboutPane`: app name, version from `Bundle.main` (`CFBundleShortVersionString` + build), "MIT License", "Source code on GitHub" link (`https://github.com/OWNER/gauge` placeholder — listed in the report), and a "Quit Gauge" button. "Check for Updates…" is deferred until Sparkle lands (Plan 2) — no dead button.
  - `SettingsModel` exposes per-item `options` and setters that write `SettingsStore` and call `controller.reload()` so the menu bar updates live.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** `xcodebuild` → BUILD SUCCEEDED, no warnings; `scripts/lint.sh` clean; full package suite PASS.
- [ ] **Step 3:** Launch and verify manually (or with computer use if granted) against the mockup `full-app.html` — including the Menu Bar Style group spacing (14/14/16/14 pt) — in Light and Dark mode, with Increase Contrast on once: sidebar rows look like System Settings with "Off" when disabled; clicking each picture tile changes the preview strip and the real menu bar item at once; "Show value next to graph/meter" appears only for Graph/Ring/Bar; enabling the CPU warning at 50% turns the menu bar value red under load and back when it drops; About shows version and Quit works. Save screenshots under the SDD workspace and list them in the report.
- [ ] **Step 4:** `git commit -m "feat(app): System Settings–style item pages with picture-tile style picker"`

### Task 8: Docs and contributor template

**Files:**
- Modify: `docs/ADDING_A_FEATURE.md`, `docs/ARCHITECTURE.md`, `CHANGELOG.md`, `CONTRIBUTING.md` (Manual QA list), `README.md` (features list)
- Test: Plan 1 Task 11 link check.

- [ ] **Step 1:** ADDING_A_FEATURE: replace the "draw your own menu bar label" guidance with `MenuBarItem` fields + `MenuBarReading`; add the dropdown recipe (container → header → graph tile → 1–2 detail tiles → `menuItems`), the colour-per-meaning table (`GaugeColor`), the warning-rule recipe, and "use `#Preview`s". ARCHITECTURE: GaugeUI's MenuBar/ and Dropdown/ parts and who renders what. CHANGELOG [Unreleased]: Added entries. CONTRIBUTING Manual QA: the Task 6/7 checks. README: features list mentions five menu bar styles and the System Settings–style window.
- [ ] **Step 2:** Link check (Plan 1 Task 11 Step 2 command) → every target exists; `scripts/lint.sh` clean.
- [ ] **Step 3:** `git commit -m "docs: document the shared menu bar and dropdown parts"`
