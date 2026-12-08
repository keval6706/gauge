# Bluetooth device batteries in the menu bar

Status: for approval · 2026-12-08 · reviewed by a builder; calls marked "Builder's call, reviewed"

## Intent

See the battery of Bluetooth accessories (AirPods, Magic Mouse, Magic Keyboard, Magic
Trackpad) at a glance in the menu bar, the way Gauge already shows the Mac's own battery.
The user picks which devices appear by dragging them between two lists on the Battery
page of Settings, in native macOS style (grouped `Form`, as the rest of Settings).

## Goals

- Each chosen device gets **its own menu bar item**, for example `🖱 50%`, next to the
  other Gauge items. The Mac's own Battery item is unchanged.
- The Battery page gets a **Devices** part with two lists, **Show in Menu Bar** and
  **Available**. Dragging a device from one list to the other adds or removes its item.
- A chosen device's item **disappears while the device is disconnected** and comes back,
  in the same place, when it reconnects.
- Chosen devices appear in **General → Menu Bar Order**, so they can be placed anywhere
  among the other items. Disconnected ones are dimmed there (as items that are off are).
- The Mac's **Battery dropdown** (clicking the Battery item) lists every connected device
  that reports a battery, each with its name, percentage and a bar (requested by the user
  with a screenshot: "Keval's Magic Mouse  50%" over a bar).
- **AirPods** (and other buds that report left and right) show the **lower** earbud level
  in the menu bar; the dropdown shows case, left and right.

## Non-goals

- Devices that report no battery level (the user's JBL speakers and headsets): not listed.
- iPhone, iPad and Apple Watch batteries: macOS doesn't report them to apps.
- History charts for devices.
- Settings pages in the sidebar for devices. They are managed from the Battery page only.
- Per-device style choice. Device items always use the Symbol & Value style.

## Anti-goals (failure even if it works)

- **Any permission prompt.** Reading must not need Bluetooth (TCC) permission, so no
  `IOBluetooth` and no Core Bluetooth scanning.
- **Stale levels shown as live.** macOS keeps the last known levels of disconnected
  AirPods (seen on this Mac: disconnected AirPods Pro still report 61/67/66 %). A device
  only counts as present when macOS lists it as connected.
- **Noticeable cost.** No polling at all while no device is chosen and Settings is closed.
- **Unreliable dragging.** The lists must not repeat the first Menu Bar Order attempt,
  where a drop only worked when released exactly on a row (see `MenuBarOrderSection`).

## Constraints

- macOS 14+, Swift 6 strict concurrency, not sandboxed, signed with Developer ID.
- Follow `BatteryFeature`'s layout: `Reader/` (I/O → snapshots), `Model/` (observable
  state), `Views/`. TDD with Swift Testing; readers behind protocols with fakes.
- Settings keys stay `item.<id>.*` so existing per-item settings (enabled, warning) work.

## What macOS reports (measured on the user's MacBook)

| Source | Gives | Cost |
|---|---|---|
| IOKit, `AppleDeviceManagementHIDEventService` | `BatteryPercent` and `DeviceAddress` of Apple HID accessories (mouse, keyboard, trackpad). `Product` may be empty (it was for the Magic Mouse). Present only while connected. | microseconds |
| `system_profiler SPBluetoothDataType -json` | `device_connected` / `device_not_connected`, each device's name, `device_address`, `device_minorType` (Mouse, Keyboard, Headphones…), and for AirPods `device_batteryLevelLeft/Right/Case` (and `…Main` for single-battery devices) as `"61%"` strings. The Magic Mouse had no level here. | ~60 ms, a child process |

The two are merged by Bluetooth address: IOKit gives HID levels, system_profiler gives
names, kinds, connection state and AirPods levels.

## Approaches considered

1. **Extend the Battery feature** (chosen). Battery reads device levels too and adds
   one menu bar item per chosen device; the lists live on the Battery page, where the
   user asked for them. On Macs without a built-in battery the feature stays available
   for devices only, with the Mac battery's item and tiles hidden.
2. A separate Devices feature with its own page: cleaner internally and the same on
   every Mac, but the lists leave the Battery page, which isn't what the user described.
3. The app managing device items itself, outside the feature system: quickest, but
   skips styles, dropdowns and the order list that every other item gets. Dropped.

The user picked 1; they also picked separate items per device (over one combined Battery
item) and disappear-when-disconnected (over staying dimmed with the last level).

## Design

### Reading devices (`BatteryFeature/Reader`)

- `DeviceBatteryReading` protocol, `SystemDeviceBatteryReader` implementation, fakes in
  tests. Returns `[DeviceBattery]` for **connected** devices with at least one level:
  - `id`: the address, lowercased with `:` (`00:81:2a:9c:7c:07`), stable across reconnects
  - `name`, `kind` (mouse, keyboard, trackpad, headphones, other, from `device_minorType`)
  - `parts`: the levels it reports (`main`, `left`, `right`, `case`), each 0…1
  - `level`: the menu bar value: `main` if present, else the lower of `left`/`right`;
    the case alone never drives it (buds in the case are not in use)
  - *(Builder's call, reviewed.)* A device counts as present only when it is connected
    **and** has a `level`. AirPods reporting only a case level are treated as not
    present, so their item disappears; `level` is therefore never optional past the
    reader.
- Parsing system_profiler JSON and merging with IOKit are pure functions, unit-tested
  with recorded JSON (including the disconnected-AirPods case above).
- `system_profiler` runs off the main actor with a timeout (5 s); a failure logs and
  keeps the last good IOKit readings.

### Refresh

- IOKit levels: every sampler tick while at least one device is chosen, or the Battery
  page is open.
- system_profiler: at most every 30 s under the same conditions, and once when the
  Battery page opens or a device dropdown opens.
- A chosen device that leaves the connected list disappears at the next refresh (so up
  to 30 s for AirPods, one tick for HID accessories).

### Remembered devices (`GaugeCore.SettingsStore`)

- `knownDevices: [id: (name, kind)]`, written when a device is first seen, so a chosen
  but disconnected device can still be named in Show in Menu Bar and Menu Bar Order.
- "Chosen" is the existing `item.<itemID>.enabled` flag, default off. Device item ids
  are `battery.device.<address>`.

### Items that change at runtime (`GaugeUI` + app)

- `Feature` gains a default-no-op hook the app sets, for example
  `func observeMenuBarItems(_ onChange: @escaping @MainActor () -> Void)`. Battery calls
  it when a device connects, disconnects or is chosen.
- `MenuBarItem` gains `isPresent` (default true) and `hasSettingsPage` (default true).
  Battery returns an item for **every chosen device**, present or not, so the order and
  lists can name it; `isPresent` is false while disconnected.
- `StatusBarController.reload()` shows items that are enabled **and** present.
- `SettingsModel` rebuilds `entries` on the hook (keeping `MenuBarOrder`). The sidebar
  and the Welcome window skip items without a settings page. Menu Bar Order lists them,
  dimmed with "Not Connected" while not present.
- *(Builder's call, reviewed.)* On a Mac without a built-in battery the `battery` item is
  **not returned at all**, so it never shows in Menu Bar Order, the Welcome window or
  the sidebar as an item. `BatteryMonitor.isAvailable` becomes true, and the feature
  offers a **feature page** instead: `Feature` gains an optional page (title, symbol,
  view; default none) that `SettingsModel` lists in the sidebar under Menu Bar Items
  when the feature has no item with a settings page. On a MacBook the Devices part is
  appended below the `battery` item's existing page; on a desktop the page holds only
  Devices. `isPresent` is used only for devices.

### Device items

- Symbol & Value only; symbol by kind: `magicmouse`, `keyboard`, `rectangle.and.hand.point.up.left` (trackpad),
  `airpodspro` / `airpods` / `headphones`, else `battery.100percent`.
- *(Builder's call, reviewed.)* Warning: one shared setting for all devices, in the
  Devices part of the Battery page: "Highlight in red below" with a slider
  (5–50 %, default on at 20 %). Charging state isn't read (not reported for HID
  accessories), so a device in a charging case can still turn red.
- Dropdown: name, the level, and for buds a row each for left, right and case; plus
  "Open Bluetooth Settings…".

### The Battery dropdown

- A **Devices** tile below Health and Power in `BatteryDetailView`, listing every
  **connected** device with a level (chosen or not): name and percentage on one line, a
  `CapacityBar` (GaugeUI, as Disk's volumes) below. Buds show their `level` (lower bud).
- Hidden when no device is connected. Opening the dropdown forces a report refresh
  (`detailDidOpen`); while it is open, devices refresh every sampler tick (report at
  most every 30 s).
- On a Mac without a built-in battery there is no Battery dropdown, so this tile only
  exists on Macs with a battery; device items' own dropdowns cover desktops.

### Settings: the Devices part of the Battery page

```
Show in Menu Bar
  🖱  Keval's Magic Mouse            50%    ≡
  🎧  Keval Gangani's AirPods Pro    Not Connected  ≡   (dimmed)
Available
  ⌨️  Magic Keyboard                 82%    ≡
  (empty: "Connected Bluetooth devices that report a battery appear here.")
```

- Native grouped sections, rows like Menu Bar Order (icon, name, level, handle).
- Dragging uses the same approach as `MenuBarOrderSection`: rows drawn by the list
  itself and moved with a plain drag gesture, so a drag can't miss. Releasing over the
  other section moves the device there; the target section highlights while hovered.
- Order inside Show in Menu Bar follows the menu bar order; reordering stays in General.
- VoiceOver: "Show in Menu Bar" / "Remove from Menu Bar" actions on each row.
- Available lists connected, not-chosen devices only.

## Left to the builder

- Exact refresh plumbing (sampler subscription vs. own timer) within the limits above.
- File names and splitting, view composition, animations.
- How the HID name is found when `Product` is empty (address match is expected to do).
- Whether to check, in a short spike before the plan, that `system_profiler` runs from
  the signed app without a prompt (it did from Terminal); if it doesn't, stop and report.

## Risks

- `system_profiler` output keys are undocumented and could change; parsing must ignore
  unknown keys and log once when nothing parses.
- Third-party devices that report a level only through Apple's private APIs won't appear.
