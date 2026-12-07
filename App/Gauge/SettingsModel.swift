import GaugeCore
import GaugeUI
import HistoryKit
import Observation

/// Observable front for `SettingsStore` used by the Settings window. Every change is
/// persisted immediately and applied to the menu bar (`StatusBarController.reload()`,
/// since each status item renders a snapshot of its options) and to the sampler.
@MainActor
@Observable
final class SettingsModel {
    /// A menu bar item together with the feature that contributes it.
    struct Entry: Identifiable {
        /// The item's id, which is also its settings key.
        let id: String
        let item: MenuBarItem
        let feature: any Feature

        @MainActor init(item: MenuBarItem, feature: any Feature) {
            self.id = item.id
            self.item = item
            self.feature = feature
        }
    }

    /// Sampling intervals offered in Settings, in seconds.
    static let intervalChoices = [1, 2, 5]

    /// Every menu bar item of the features that can run on this Mac, in menu bar order.
    let entries: [Entry]

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let sampler: Sampler
    @ObservationIgnored private let controller: StatusBarController

    /// Records history; nil until its store has been opened off the main actor.
    @ObservationIgnored private var historyRecorder: HistoryRecorder?
    /// True when history was turned off before the recorder was ready, so the history kept
    /// from earlier runs still has to be deleted.
    @ObservationIgnored private var clearsHistoryWhenReady = false
    /// The last queued recorder call; each new one waits for it, so quick toggles apply in order.
    /// Internal so tests can await it.
    @ObservationIgnored private(set) var historyWork: Task<Void, Never>?

    private var enabled: [String: Bool] = [:]
    private var itemOptions: [String: MenuBarOptions] = [:]

    /// Display unit for temperatures. Changing it redraws the menu bar, whose items read
    /// the unit when they are rebuilt.
    var temperatureUnit: TemperatureUnit {
        didSet {
            settings.temperatureUnit = temperatureUnit
            controller.reload()
        }
    }

    /// Sampling interval in whole seconds (one of `intervalChoices`).
    var intervalSeconds: Int {
        didSet {
            settings.interval = .seconds(intervalSeconds)
            sampler.interval = settings.interval
        }
    }

    /// Whether history is recorded. Turning it off deletes all recorded history.
    var keepsHistory: Bool {
        didSet {
            settings.keepsHistory = keepsHistory
            guard historyRecorder != nil else {
                if !keepsHistory { clearsHistoryWhenReady = true }
                return
            }
            let isOn = keepsHistory
            enqueueHistoryWork { await $0.setEnabled(isOn) }
        }
    }

    /// Whether the history store is open, so history can be cleared. False until the recorder
    /// is ready, and for good if the store couldn't be opened.
    private(set) var isHistoryAvailable = false

    init(
        features: [any Feature], settings: SettingsStore, sampler: Sampler,
        controller: StatusBarController
    ) {
        self.entries = features.filter(\.isAvailable).flatMap { feature in
            feature.menuBarItems.map { Entry(item: $0, feature: feature) }
        }
        self.settings = settings
        self.sampler = sampler
        self.controller = controller
        self.intervalSeconds = Int(settings.interval.components.seconds)
        self.temperatureUnit = settings.temperatureUnit
        self.keepsHistory = settings.keepsHistory
        for item in entries.map(\.item) {
            enabled[item.id] = settings.isEnabled(itemID: item.id, default: item.defaultEnabled)
            itemOptions[item.id] = item.options(in: settings)
        }
    }

    /// The entry for the item with `id`, if it exists on this Mac.
    func entry(id: String) -> Entry? {
        entries.first { $0.id == id }
    }

    /// Whether `item` is shown in the menu bar.
    func isEnabled(_ item: MenuBarItem) -> Bool {
        enabled[item.id] ?? item.defaultEnabled
    }

    /// Shows or hides `item` in the menu bar.
    func setEnabled(_ isOn: Bool, _ item: MenuBarItem) {
        settings.setEnabled(isOn, itemID: item.id)
        enabled[item.id] = isOn
        controller.reload()
    }

    /// How `item` is drawn in the menu bar.
    func options(_ item: MenuBarItem) -> MenuBarOptions {
        itemOptions[item.id] ?? item.options(in: settings)
    }

    /// Changes the display style of `item`.
    func setStyle(_ style: MenuBarStyle, _ item: MenuBarItem) {
        settings.setStyle(style, itemID: item.id)
        refreshOptions(item)
    }

    /// Shows or hides the value next to `item`'s graph or meter.
    func setShowValue(_ isOn: Bool, _ item: MenuBarItem) {
        settings.setShowValue(isOn, itemID: item.id)
        refreshOptions(item)
    }

    /// Turns `item`'s red warning on or off.
    func setWarningEnabled(_ isOn: Bool, _ item: MenuBarItem) {
        settings.setWarningEnabled(isOn, itemID: item.id)
        refreshOptions(item)
    }

    /// Changes the value at which `item` turns red. The value is saved and the Settings
    /// preview updates at once; pass `updatesMenuBar: false` while a slider is being
    /// dragged and call `updateMenuBar()` when the drag ends.
    func setWarningThreshold(_ threshold: Double, _ item: MenuBarItem, updatesMenuBar: Bool = true) {
        settings.setWarningThreshold(threshold, itemID: item.id)
        refreshOptions(item, updatesMenuBar: updatesMenuBar)
    }

    /// Hands over the recorder once its store is open. Create `recorder` with the current
    /// `keepsHistory`; if history was turned off while it was opening, this deletes it now.
    func attachHistoryRecorder(_ recorder: HistoryRecorder) {
        historyRecorder = recorder
        isHistoryAvailable = recorder.isAvailable
        if clearsHistoryWhenReady {
            clearsHistoryWhenReady = false
            enqueueHistoryWork { await $0.clear() }
        }
    }

    /// Deletes all recorded history.
    func clearHistory() {
        enqueueHistoryWork { await $0.clear() }
    }

    /// Redraws the menu bar with the saved settings.
    func updateMenuBar() {
        controller.reload()
    }

    /// Runs `work` on the recorder after every recorder call queued before it.
    private func enqueueHistoryWork(_ work: @escaping @MainActor (HistoryRecorder) async -> Void) {
        guard let historyRecorder else { return }
        let previous = historyWork
        historyWork = Task {
            await previous?.value
            await work(historyRecorder)
        }
    }

    /// Re-reads `item`'s options from the store, so the Settings window shows exactly what
    /// was saved, and redraws the menu bar with them unless told not to.
    private func refreshOptions(_ item: MenuBarItem, updatesMenuBar: Bool = true) {
        itemOptions[item.id] = item.options(in: settings)
        if updatesMenuBar {
            controller.reload()
        }
    }
}
