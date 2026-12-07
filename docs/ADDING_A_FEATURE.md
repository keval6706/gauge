# Adding a feature

A feature is a self-contained module that adds one or more items to the menu bar and a popover with details. `CPUFeature` is the reference implementation and the walkthrough below; copy its layout. (The design spec planned a small "Uptime" example for this guide; the real CPU feature replaced it, so the guide describes code that ships.) This guide describes what is in the code today. Read [ARCHITECTURE.md](ARCHITECTURE.md) first.

## Naming

For a feature called `<Name>` (for example `Memory`):

- SwiftPM module and folder: `<Name>Feature` (`Packages/GaugeKit/Sources/MemoryFeature`).
- The `Feature`-conforming class: `<Name>Monitor` (`MemoryMonitor`).
- Test module: `<Name>FeatureTests`.

## The edits

Adding a feature touches only the Swift package; the Xcode project never changes.

1. **A module folder** `Packages/GaugeKit/Sources/<Name>Feature/` (layout below).
2. **Package.swift** in `Packages/GaugeKit`: add the feature's target and test target, and add the feature to the `GaugeFeatures` target's dependencies.

   ```swift
   .target(name: "MemoryFeature", dependencies: ["GaugeCore", "GaugeUI", "SystemKit"]),
   .testTarget(name: "MemoryFeatureTests", dependencies: ["MemoryFeature", "GaugeCore", "SystemKit"]),
   // ...
   .target(name: "GaugeFeatures", dependencies: ["GaugeUI", "CPUFeature", "MemoryFeature"]),
   ```

   A feature module never depends on another feature module, and needs no library product of its own: the app links `GaugeFeatures`, which pulls in every feature.
3. **The registry**, `Packages/GaugeKit/Sources/GaugeFeatures/FeatureRegistry.swift`: import the module and add one line to `makeAll()`. The order is the menu bar order.

   ```swift
   @MainActor public static func makeAll() -> [any Feature] {
       [CPUMonitor(), MemoryMonitor()]
   }
   ```

`GaugeFeaturesTests` then checks the new feature automatically: feature ids and menu bar item ids must be unique across the app, and every feature needs at least one item with at least one style.

## Module layout (CPUFeature as the template)

```
CPUFeature/
├── CPUMonitor.swift            the Feature-conforming class and its menu bar items
├── Reader/
│   ├── CPUReading.swift        CPUReading protocol, CPUSnapshot, SystemCPUReader (calls SystemKit)
│   └── CPULoadCalculator.swift pure functions: two snapshots -> load figures
├── Model/
│   └── CPUModel.swift          @MainActor @Observable state, history, status
├── Resources/
│   └── Localizable.xcstrings   the module's user-facing strings
└── Views/
    ├── CPUMenuBarLabel.swift   the menu bar label, one rendering per style
    ├── CPUDetailView.swift     the popover content
    └── UnavailableStyle.swift  the shared "unavailable" modifier
```

Work through it in this order:

1. **Reader.** Define a `Sendable` protocol (`CPUReading`) with one blocking `read` that returns an immutable snapshot `struct` and may throw. Provide a real implementation that calls `SystemKit`. If you need a new system call, add it to `SystemKit` (public API preferred; see [PRIVATE_APIS.md](PRIVATE_APIS.md) for private ones) and keep `IOKit` out of the feature module.
2. **Calculator.** Put all arithmetic (rates, percentages, ranking) in pure functions over snapshots, such as `cpuUsage(from:to:processLimit:)`. Handle counter wrap-around, zero elapsed time and mismatched shapes.
3. **Model.** A `@MainActor @Observable final class` holding the latest value, a `RingBuffer` for history and a `SampleStatus`. Expose `sample() async`. See "Threading" below.
4. **Views.** Render the model only; views never read the system.
5. **Monitor.** The class conforming to `Feature` that wires it together.

## The `Feature` contract

`Feature` is `@MainActor`, class-bound, and defined in `GaugeUI`. It uses `AnyView` (not associated types) so the app can hold `[any Feature]`.

| Member | Meaning |
|---|---|
| `static var id: FeatureID` | Stable identifier, for example `"cpu"`. |
| `static var displayName: LocalizedStringResource` | Name shown in Settings. |
| `static var symbolName: String` | An SF Symbol name for the Settings sidebar row (`"cpu"`). |
| `var isAvailable: Bool` | `false` hides the feature entirely, for example no battery on a Mac mini. |
| `var menuBarItems: [MenuBarItem]` | One or more items; all of them open this feature's `detailView`. |
| `var detailView: AnyView` | Popover content. |
| `var settingsView: AnyView?` | Optional settings pane; `nil` if none. |
| `func start(sampler:)` / `stop()` | Begin and end sampling. |
| `func detailDidOpen()` / `detailDidClose()` | Popover visibility. |

### Lifecycle

The app (`StatusBarController`) drives the lifecycle; do not start sampling in `init`.

- **`isAvailable`** is read each time the app reloads its status items (at launch and whenever settings change) and when the Settings window lists features. It must be cheap, side-effect free and, in practice, stable for the process lifetime. An unavailable feature is never started and has no items.
- **`start(sampler:)`** is called when the first of the feature's items becomes visible, and not again until after `stop()`. Subscribe with `sampler.subscribe { ... }` and keep the returned `SamplerSubscription`. Calling `start` twice must replace the old subscription, not stack a second one.
- **Show data promptly.** A feature can be started long after the sampler (the user enables its item in Settings), so do not wait up to one interval for the next tick: in `start(sampler:)`, reset the model's previous snapshot and take one sample right away (`Task { await model.sample() }`). The reset matters after a `stop()`: without it the first value after a restart would be averaged over the whole pause. Do the same in `detailDidOpen()` so the popover fills in at once. `CPUMonitor` does both; `CPUModel` also drops a snapshot taken less than `minimumInterval` (250 ms) after the previous one, because such a short interval cannot be measured reliably.
- **`stop()`** is called when the feature's last item is hidden. Cancel and release the subscription so no further reads happen.
- **`detailDidOpen()`** is called after the popover has been shown, and **`detailDidClose()`** after it has closed (`NSPopoverDelegate.popoverDidShow` / `popoverDidClose`). Use them to switch expensive work on and off (`CPUMonitor` turns per-process sampling on only while the popover is open). If an item is removed while its popover is open, `detailDidClose()` is still called. A popover exists only for a feature with visible items, so the feature has already been started; treat the two calls as simple on/off toggles.
- Everything above happens on the main actor.

### IDs and keys

- `FeatureID` and every `MenuBarItem.id` must be **unique across the whole app and stable forever**. They are persisted: item ids become `UserDefaults` keys `item.<id>.enabled` and `item.<id>.style` and the status item autosave name `gauge.<id>`. Renaming an id silently resets the user's choices. Use short lowercase ids (`"cpu"`).
- A feature that contributes several items (for example temperature and fans) gives each its own id.

### `MenuBarItem`

```swift
MenuBarItem(
    id: "cpu", title: Self.displayName, defaultEnabled: true,
    supportedStyles: [.value, .graph, .ring, .bar]
) { [model] style in
    AnyView(CPUMenuBarLabel(model: model, style: style))
}
```

- `supportedStyles` lists the `MenuBarStyle` cases (`.value`, `.graph`, `.ring`, `.bar`) the label can render. **The first entry is the default style.** The Settings picker offers only these, and a stored style the item does not support falls back to the first. An empty list becomes `[.value]`.
- The label closure receives the user's chosen style and must render it. Capture the model, not `self`.
- `defaultEnabled` is used until the user changes the toggle. New features that are not essential should default to `false`.

### Labels and the "unavailable" rule

Every menu bar label leads with the feature's SF Symbol and exposes one accessibility element with a label and a value. There is exactly one rule for a missing value, and every view follows it:

- Text shows the em dash "—".
- Graphs and meters stay in place (so the menu bar does not jump) but are dimmed by the shared `dimmedWhenUnavailable(_:)` modifier, so stale or empty data is never mistaken for live data.

The model exposes a property that is `nil` when `status == .unavailable` (`CPUModel.displayedLoad`); views derive both the text and the dimming from it. The modifier currently lives in `CPUFeature/Views/UnavailableStyle.swift`; when a second feature needs it, move it to `GaugeUI` rather than copying it.

## Threading

- Models and `Feature`s are `@MainActor`. Never block the main actor.
- Do the blocking read off the main actor and assign the result back on it, as `CPUModel` does:

  ```swift
  private nonisolated static func read(from reader: any CPUReading, ...) async -> Result<CPUSnapshot, any Error> {
      await Task.detached(priority: .utility) { Result { try reader.read(...) } }.value
  }
  ```

  The snapshot is a `Sendable` value type; the model then updates its state on the main actor.
- Ignore out-of-order results (compare timestamps) and keep the last good value when a read fails: `.stale` after a failure, `.unavailable` after repeated failures or if the first read fails.

## Localization

User-facing strings live in the module's own String Catalog, `Sources/<Name>Feature/Resources/Localizable.xcstrings`, declared in `Package.swift` as `resources: [.process("Resources/Localizable.xcstrings")]` (the package sets `defaultLocalization: "en"`). A plain `Text("Total")` would look in the app's catalog instead, so always pass the module bundle:

```swift
Text("Total", bundle: .module)
Text("Core \(index + 1)", bundle: .module)                 // catalog key "Core %lld"
.accessibilityLabel(Text("CPU history", bundle: .module))
public static let displayName = LocalizedStringResource("CPU", bundle: .atURL(Bundle.module.bundleURL))
```

This includes accessibility labels and Swift Charts value labels. Use `Text(verbatim:)` for symbols such as "—". SwiftPM does not extract keys automatically: add each new key to the catalog by hand (or open the catalog in Xcode).

## Logging

Use the shared logger, with your feature id as the category, and log only status changes, not every tick:

```swift
private let logger = Log.logger(category: "cpu")
logger.error("CPU read failed: \(String(describing: error), privacy: .public)")
```

Mark values `privacy: .public` only when they contain nothing personal.

## Native look

The app must look like a first-party Apple utility:

- Use standard SwiftUI controls (`Toggle`, `Picker`, `Form` with `.formStyle(.grouped)`, `List`, `Chart`).
- Use SF Symbols for every icon, system fonts and text styles, and semantic colors and materials (`.primary`, `.secondary`, `.tint`, `Color(nsColor: .controlAccentColor)`).
- No custom colors, gradients, hand-drawn controls or bespoke chrome. Light and Dark mode, accent color and accessibility settings then work automatically.
- Give every label and graph an accessibility label and value.
- Format numbers, percentages and bytes with Foundation format styles (see `Formatters` in `GaugeCore`), not hand-written string code.

## Tests

Mirror `CPUFeatureTests`. Use Swift Testing and a fake reader (`Tests/CPUFeatureTests/Support/FakeCPUReader.swift`).

- [ ] **Calculator** (pure functions): normal case; counters that wrapped; zero elapsed time; mismatched shapes (cores or items appearing and disappearing); items that appear or exit between snapshots; a counter that goes backwards; result limits and ordering.
- [ ] **Model**: the first sample is only a baseline; the second produces a value; a failure marks `.stale` and repeated failures `.unavailable`; a failure before any success is `.unavailable`; recovery after failures; history is bounded by capacity; an out-of-order snapshot is ignored; options such as `includeProcesses` reach the reader.
- [ ] **Monitor**: `id`, `symbolName` and the items' ids and styles are as expected; `detailDidOpen()` and `detailDidClose()` toggle the expensive work and opening samples at once; `start(sampler:)` samples immediately from a fresh baseline and on ticks, and `stop()` really unsubscribes.
- [ ] **Real reader**: a smoke test asserting plausible values. If it needs hardware a CI virtual machine lacks (SMC, HID sensors), tag it `.hardware` and guard it with `.enabled(if: !skipHardware)`; copy `Tests/SystemKitTests/Support/Hardware.swift` for both. CI sets `GAUGE_SKIP_HARDWARE=1`.

Wait on conditions with a polling helper rather than fixed sleeps. Then run:

```sh
swift test --package-path Packages/GaugeKit
scripts/lint.sh
```

and add a line to `CHANGELOG.md` under `[Unreleased]`.
