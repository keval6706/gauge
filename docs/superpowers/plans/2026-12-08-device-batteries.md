# Bluetooth Device Batteries Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show the battery of chosen Bluetooth accessories as their own menu bar items, chosen by dragging between Show in Menu Bar and Available on the Battery page.

**Architecture:** SystemKit reads raw data (IOKit HID battery percents; the `system_profiler SPBluetoothDataType -json` report). BatteryFeature merges them into `DeviceBattery` values, keeps them in an observable model, and returns one `MenuBarItem` per chosen device. `Feature` and `MenuBarItem` gain small hooks so items can change at runtime; the app's `StatusBarController` and `SettingsModel` follow them.

**Tech Stack:** Swift 6, SwiftUI, IOKit, Swift Testing, Xcode project `App/Gauge.xcodeproj` + package `Packages/GaugeKit`.

**Spec:** `docs/superpowers/specs/2026-12-08-device-batteries-design.md`

## Global Constraints

- macOS 14+, Swift 6 strict concurrency; no new dependencies.
- No Bluetooth permission: no `IOBluetooth`, no Core Bluetooth.
- A device is present only if listed under `device_connected` **and** it has a level (`main`, or `left`/`right`); case-only is not present.
- Device item id: `battery.device.<address>`, address lowercased with `:` separators.
- Device items: Symbol & Value only (`supportedStyles: [.value]`, which renders as Symbol & Value), `hasSettingsPage: false`, default enabled `false`.
- Report refresh at most every 30 s; `system_profiler` timeout 5 s; HID every sampler tick.
- No polling while no device item is enabled and the Battery page is closed.
- Device warning: one shared rule, below, range 0.05…0.5, step 0.05, default 0.2, default on.
- Copy: "Devices", "Show in Menu Bar", "Available", "Not Connected", "Connected Bluetooth devices that report a battery appear here.", "Open Bluetooth Settings…", "Case", "Left", "Right", "Show in Menu Bar"/"Remove from Menu Bar" (VoiceOver actions).
- Run `scripts/lint.sh` clean before each commit.

## Review Focus

1. **Disconnected AirPods with cached levels** in `device_not_connected` must never appear (Task 2 test `ignoresDisconnectedDevicesEvenWithLevels`).
2. **A chosen device that is disconnected at launch** must still be named in lists and the order (from `knownDevices`) and show no menu bar item (Task 5 test `chosenButDisconnectedDeviceIsNamedButNotPresent`).
3. **Reconnecting a chosen device while every Gauge item is otherwise off** must bring its item back: the feature keeps polling while any item is *enabled*, not only *shown* (Task 4 test `featureRunsWhileAnItemIsEnabledButNotPresent`).
4. **`system_profiler` failing or hanging** keeps the last HID levels and doesn't block the main actor (Task 2 test `unparsableReportYieldsHIDDevicesWithoutNames` + timeout in Task 1).
5. **Two devices with the same name** (two "Magic Mouse") stay distinct by address (Task 2 test `devicesAreKeyedByAddress`).

---

### Task 0: Spike — the report from the signed app (throwaway)

- [ ] **Step 1:** In a scratch copy of the Debug app (bundle id `io.github.keval6706.gauge.uitest`), run `Process` `/usr/sbin/system_profiler SPBluetoothDataType -json` at launch and log the byte count. Run it; confirm non-empty output and **no permission prompt**. If a prompt appears or output is empty, stop and report to the user.
- [ ] **Step 2:** Discard the spike (`git checkout -- .`).

### Task 1: SystemKit readers

**Files:**
- Create: `Packages/GaugeKit/Sources/SystemKit/Bluetooth/AccessoryBatteries.swift`
- Create: `Packages/GaugeKit/Sources/SystemKit/Bluetooth/BluetoothReport.swift`
- Test: `Packages/GaugeKit/Tests/SystemKitTests/AccessoryBatteriesTests.swift`

**Interfaces:**
- Produces: `public struct HIDAccessoryBattery: Sendable, Equatable { public let address: String; public let product: String; public let percent: Int }`
- Produces: `public enum AccessoryBatteries { public static func read() -> [HIDAccessoryBattery] }` — matches IOKit class `AppleDeviceManagementHIDEventService`, keys `BatteryPercent`, `DeviceAddress` (`00-81-2a-…` → normalize to `00:81:2a:…`), `Product`; skips services without both.
- Produces: `public enum BluetoothReport { public static func read(timeout: Duration = .seconds(5)) async throws -> Data }` — runs `/usr/sbin/system_profiler SPBluetoothDataType -json` off the main actor; terminates and throws `SystemKitError` on timeout or non-zero exit.
- Produces: `public static func normalizedAddress(_ raw: String) -> String` on `AccessoryBatteries` (lowercase, `-` → `:`).

- [ ] **Step 1:** Test `normalizesAddresses`: `#expect(AccessoryBatteries.normalizedAddress("00-81-2A-9C-7C-07") == "00:81:2a:9c:7c:07")`, and `"00:81:2A:…"` gives the same.
- [ ] **Step 2:** Test `readingNeverCrashes`: `_ = AccessoryBatteries.read()` (smoke, as other SystemKit live tests do). Run `swift test --filter AccessoryBatteriesTests` → FAIL (missing symbols).
- [ ] **Step 3:** Implement both files.
- [ ] **Step 4:** Run the filter → PASS. Commit `feat: read accessory batteries and the Bluetooth report`.

### Task 2: Device batteries from the readings (BatteryFeature/Reader)

**Files:**
- Create: `Packages/GaugeKit/Sources/BatteryFeature/Reader/DeviceBattery.swift`
- Create: `Packages/GaugeKit/Sources/BatteryFeature/Reader/DeviceBatteryParser.swift`
- Create: `Packages/GaugeKit/Sources/BatteryFeature/Reader/DeviceBatteryReading.swift`
- Test: `Packages/GaugeKit/Tests/BatteryFeatureTests/DeviceBatteryParserTests.swift` (+ JSON fixtures as string literals in the test file)

**Interfaces:**
- Consumes: Task 1 types.
- Produces:
  - `public enum DeviceKind: String, Sendable, Codable { case mouse, keyboard, trackpad, headphones, other }` from `device_minorType` (`Mouse`, `Keyboard`, `Trackpad`, `Headphones`/`Headset`, else `other`).
  - `public struct DeviceBattery: Sendable, Equatable, Identifiable { id: String /*address*/, name: String, kind: DeviceKind, main: Double?, left: Double?, right: Double?, case: Double?; var level: Double /* main ?? min(left, right) */ }` — only constructed when a level exists.
  - `enum DeviceBatteryParser { static func devices(report: Data?, hid: [HIDAccessoryBattery]) -> [DeviceBattery] }` — connected entries only; HID percent fills `main` by address; name from report, else HID `product`, else "Bluetooth Device"; sorted by name.
  - `public protocol DeviceBatteryReading: Sendable { func hidBatteries() -> [HIDAccessoryBattery]; func report() async -> Data? }` and `struct SystemDeviceBatteryReader: DeviceBatteryReading` (logs and returns `nil` on report failure).

- [ ] **Step 1:** Tests (each `#expect` on `DeviceBatteryParser.devices(...)`):
  - `connectedMouseTakesItsLevelFromHID`: report lists Magic Mouse connected, no level; HID 50 → one device, `kind == .mouse`, `level == 0.5`.
  - `ignoresDisconnectedDevicesEvenWithLevels`: AirPods only under `device_not_connected` with 61/67/66 % → `[]`.
  - `airPodsUseTheLowerBud`: connected, Left 68 %, Right 67 %, Case 61 % → `level == 0.67`, `case == 0.61`.
  - `caseOnlyIsNotPresent`: connected, only Case 61 % → `[]`.
  - `deviceWithoutAnyLevelIsSkipped`: connected speaker, no level, no HID → `[]`.
  - `devicesAreKeyedByAddress`: two "Magic Mouse" with different addresses and HID levels → 2 devices, distinct ids.
  - `unparsableReportYieldsHIDDevicesWithoutNames`: `report: Data("x".utf8)`, HID product "Magic Keyboard" 80 → one device named "Magic Keyboard", kind `.other`.
- [ ] **Step 2:** `swift test --filter DeviceBatteryParserTests` → FAIL.
- [ ] **Step 3:** Implement; percent strings parse `"61%"` → 0.61, ignore others.
- [ ] **Step 4:** → PASS. Commit `feat: turn Bluetooth readings into device batteries`.

### Task 3: Remembered devices and the device warning (GaugeCore)

**Files:**
- Modify: `Packages/GaugeKit/Sources/GaugeCore/SettingsStore.swift`
- Test: `Packages/GaugeKit/Tests/GaugeCoreTests/SettingsStoreTests.swift`

**Interfaces:**
- Produces: `public struct KnownDevice: Codable, Sendable, Equatable { public let name: String; public let kind: String }` and `public var knownDevices: [String: KnownDevice]` (key `devices.known`, JSON data; unreadable → `[:]`).

- [ ] **Step 1:** Tests `knownDevicesRoundTrip` and `unreadableKnownDevicesAreEmpty` (store `"x"` under `devices.known`). The device warning reuses the per-item keys of a fixed id `battery.devices` (`warningEnabled(itemID:default:)`, `warningThreshold(itemID:rule:)`) — no new store API.
- [ ] **Step 2:** FAIL → implement → PASS. Commit `feat: remember Bluetooth devices`.

### Task 4: Items that change at runtime (GaugeUI + app)

**Files:**
- Modify: `Packages/GaugeKit/Sources/GaugeUI/MenuBar/MenuBarItem.swift`, `Packages/GaugeKit/Sources/GaugeUI/Feature.swift`
- Modify: `App/Gauge/StatusBarController.swift`, `App/Gauge/SettingsModel.swift`, `App/Gauge/AppDelegate.swift`, `App/Gauge/SettingsView.swift`, `App/Gauge/ItemSettingsPane.swift`, `App/Gauge/MenuBarOrderSection.swift`
- Test: `App/GaugeTests/StatusBarControllerTests.swift`, `App/GaugeTests/MenuBarOrderSettingsTests.swift`

**Interfaces:**
- Produces on `MenuBarItem`: `public let isPresent: Bool` (init param, default `true`), `public let hasSettingsPage: Bool` (default `true`).
- Produces on `Feature` (with default implementations): `func observeMenuBarItems(_ onChange: @escaping @MainActor () -> Void)` (no-op); `func settingsSections(for itemID: String) -> AnyView?` (nil); `var settingsPage: FeatureSettingsPage?` (nil).
- Produces: `public struct FeatureSettingsPage { public let title: LocalizedStringResource; public let symbolName: String; public let tint: Color; public let summary: LocalizedStringResource; public let content: AnyView }` in GaugeUI.
- Produces on `SettingsModel`: `func refreshEntries()` — rebuilds `entries` (saved order) and re-reads enabled/options; `var featurePages: [(feature: any Feature, page: FeatureSettingsPage)]` for features whose items all lack settings pages.
- `StatusBarController`: registers `observeMenuBarItems` on every feature at init, calling `reload()` then a new `onItemsChange: (@MainActor () -> Void)?` that `AppDelegate` points at `settingsModel.refreshEntries()`.

- [ ] **Step 1:** Tests in `StatusBarControllerTests` (extend `ItemsFeature` with optional `present: Set<String>` and a stored change callback):
  - `itemsThatAreNotPresentAreNotShown`: a2 enabled, not present → `displayedItemIDs == ["a1"]`.
  - `featureRunsWhileAnItemIsEnabledButNotPresent`: one item, enabled, not present → `startCount == 1`.
  - `itemsChangeReloadsTheMenuBar`: flip a2 to present and fire the callback → `displayedItemIDs == ["a1", "a2"]` and `onItemsChange` called once.
- [ ] **Step 2:** Tests in `MenuBarOrderSettingsTests`: `refreshEntriesPicksUpNewItems` (feature adds "headset"; after `refreshEntries()`, `entries` ends with it and keeps saved order for the rest); `featurePageListedWhenNoItemHasAPage`.
- [ ] **Step 3:** Run app tests (`xcodebuild test … -only-testing:GaugeTests/StatusBarControllerTests -only-testing:GaugeTests/MenuBarOrderSettingsTests`) → FAIL.
- [ ] **Step 4:** Implement. In `reload()`: wanted = enabled && `isPresent`; `setRunning` from enabled items (presence ignored). Sidebar: skip entries with `!hasSettingsPage`; list `featurePages` after items under Menu Bar Items (a `Pane.featurePage(FeatureID)` case). `ItemSettingsPane`: append `entry.feature.settingsSections(for:)` after Dropdown. `MenuBarOrderRow`: when `!isPresent` show "Not Connected" instead of "Off", dimmed the same way.
- [ ] **Step 5:** → PASS (full app suite). Commit `feat: let features change their menu bar items at runtime`.

### Task 5: Device items in the Battery feature

**Files:**
- Create: `Packages/GaugeKit/Sources/BatteryFeature/Model/DeviceBatteryModel.swift`
- Create: `Packages/GaugeKit/Sources/BatteryFeature/DeviceMenuBarItems.swift`
- Modify: `Packages/GaugeKit/Sources/BatteryFeature/BatteryMonitor.swift`
- Modify: `App/Gauge/AppDelegate.swift` (or wherever `BatteryMonitor` is created) to pass a `SystemDeviceBatteryReader`
- Test: `Packages/GaugeKit/Tests/BatteryFeatureTests/DeviceBatteryModelTests.swift`, `…/BatteryMonitorTests.swift`

**Interfaces:**
- Consumes: Tasks 2–4.
- Produces: `@MainActor @Observable final class DeviceBatteryModel { private(set) var connected: [DeviceBattery]; init(reader: any DeviceBatteryReading, settings: SettingsStore, now: @escaping () -> ContinuousClock.Instant); func refresh(forceReport: Bool) async; func isChosen(_ id: String) -> Bool; func setChosen(_ isOn: Bool, _ id: String); var chosenIDs: [String] /* enabled device item ids, from knownDevices */; var onChange: (@MainActor () -> Void)? }` — writes `knownDevices` for every connected device; calls `onChange` when the set of connected ids or chosen ids changes (not on level-only changes); report re-read only when 30 s passed or `forceReport`.
- `BatteryMonitor`: `init(reader:deviceReader:settings:)`; `isAvailable == true`; `menuBarItems` = (`battery` item if `hasBattery`) + one item per chosen device (`DeviceMenuBarItems.item(for:known:connected:settings:)`), `isPresent` = connected; `settingsPage` non-nil only without a built-in battery; `start` also refreshes devices each tick.

- [ ] **Step 1:** Model tests with a fake reader and a manual clock:
  - `chosenButDisconnectedDeviceIsNamedButNotPresent`: knownDevices has mouse, enabled, reader returns `[]` → item named "Keval's Magic Mouse", `isPresent == false`.
  - `reportIsReadAtMostEvery30Seconds`: two refreshes 10 s apart → fake `reportCount == 1`; at 31 s → 2; `forceReport` → read regardless.
  - `connectingAChosenDeviceFiresOnChangeOnce` and `levelChangesDoNotFireOnChange`.
  - `firstSeenDeviceIsRemembered`.
- [ ] **Step 2:** Monitor tests: `desktopHasNoMacBatteryItemButAPage` (fake `hasBattery() == false`) → no `"battery"` id, `settingsPage != nil`; `deviceItemReadsTheLowerBud` (`reading().valueText == "67%"`); `deviceItemTurnsRedBelowTheSharedThreshold`.
- [ ] **Step 3:** FAIL → implement → PASS (package + app suites). Commit `feat: show chosen Bluetooth devices as menu bar items`.

### Task 6: Device dropdown, and devices in the Battery dropdown

**Files:**
- Create: `Packages/GaugeKit/Sources/BatteryFeature/Views/DeviceDetailView.swift`
- Modify: `BatteryMonitor.swift` — `detailView(for:)` returns it for device ids; `menuItems` for device ids is "Open Bluetooth Settings…" (`x-apple.systempreferences:com.apple.BluetoothSettings`); `historyCharts(for:)` is `[]` for device ids.
- Test: `Packages/GaugeKit/Tests/BatteryFeatureTests/DeviceDetailViewTests.swift`

- [ ] **Step 1:** Test `budRowsListCaseLeftRight` on a pure helper `DeviceDetailView.rows(_ device: DeviceBattery) -> [(label: LocalizedStringResource, level: Double)]`: AirPods → Left, Right, Case in that order; mouse → one row with no label (name only).
- [ ] **Step 2:** FAIL → implement (tile style as `BatteryHealthTile`) → PASS.
- [ ] **Step 3:** Create `Packages/GaugeKit/Sources/BatteryFeature/Views/BatteryDevicesTile.swift`: `struct BatteryDevicesTile: View { let devices: [DeviceBattery] }` — `Tile(title: "Devices")`, one row per device: name (leading) and `Formatters.percent(level)` (trailing) over a `CapacityBar(fraction: level, color: GaugeColor.battery)`. Add it after `BatteryPowerTile` in `BatteryDetailView` (pass `DeviceBatteryModel.connected`), only when non-empty. `BatteryMonitor.detailDidOpen()` also calls `deviceModel.refresh(forceReport: true)`; `start`'s tick refreshes devices too.
- [ ] **Step 4:** Test in `BatteryDetailViewTests`: `devicesTileListsConnectedDevices` — with a fake device reader returning a Magic Mouse at 0.5, the detail view's devices are `["Keval's Magic Mouse"]` with level 0.5 (expose `BatteryDetailView.devices` for the test); `devicesTileHiddenWithoutDevices` → empty. Run → PASS. Commit `feat: add the device dropdown and list devices in the Battery dropdown`.

### Task 7: Devices on the Battery page

**Files:**
- Create: `Packages/GaugeKit/Sources/BatteryFeature/Views/DevicesSettingsSection.swift`
- Create: `Packages/GaugeKit/Sources/GaugeCore/TransferLists.swift` (pure logic) and test `Packages/GaugeKit/Tests/GaugeCoreTests/TransferListsTests.swift`
- Modify: `BatteryMonitor.swift` — `settingsSections(for: "battery")` and `settingsPage.content` return the section; strings in `BatteryFeature/Resources/Localizable.xcstrings`.

**Interfaces:**
- Produces: `public enum TransferLists { public enum Side { case shown, available }; public static func side(forDropAt y: Double, shownHeight: Double, headerHeight: Double) -> Side }` — the boundary is the middle of the Available header.
- Layout: one `Section("Devices")` containing one custom view (rows drawn by the view, like `MenuBarOrderList`, row height 36, ends trimmed like it): sub-header "Show in Menu Bar", rows of chosen devices (menu bar order; disconnected dimmed with "Not Connected"); sub-header "Available", rows of connected unchosen devices or the empty-state line. Drag uses a plain `DragGesture` in one named coordinate space; the hovered half highlights; on release the side decides `setChosen`. VoiceOver actions "Show in Menu Bar" / "Remove from Menu Bar". Below it, in the same section: the shared warning toggle + slider (as `ItemSettingsPane.warningRow`). `onAppear` starts a 30 s refresh (forced report on appear), `onDisappear` stops it.

- [ ] **Step 1:** `TransferListsTests`: drop at y in the shown area → `.shown`; below header middle → `.available`; exactly at middle → `.available`.
- [ ] **Step 2:** FAIL → implement → PASS.
- [ ] **Step 3:** Build the Debug test copy; on screen: drag the Magic Mouse Available → Show (item appears in the menu bar and in General → Menu Bar Order), back to Available (item gone), five drags in a row released at different points all land. Screenshot for the user.
- [ ] **Step 4:** CHANGELOG `### Added` entry; lint; full suites; commit `feat: choose Bluetooth devices on the Battery page`.
