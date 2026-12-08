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

    /// Every menu bar item of the features that can run on this Mac, shown or not, in menu
    /// bar order: the order saved in Settings, or feature order until the user moves one.
    private(set) var entries: [Entry]

    /// Pages of features whose items have no page of their own, in feature order.
    private(set) var featurePages: [(feature: any Feature, page: FeatureSettingsPage)]

    @ObservationIgnored private let features: [any Feature]
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let sampler: Sampler
    @ObservationIgnored private let controller: StatusBarController

    /// Records history. Observable itself, so `isHistoryAvailable` updates the view.
    @ObservationIgnored private let historyRecorder: HistoryRecorder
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

    /// Whether history is recorded. Turning it off deletes the history files; turning it on
    /// opens the store again.
    var keepsHistory: Bool {
        didSet {
            settings.keepsHistory = keepsHistory
            let isOn = keepsHistory
            enqueueHistoryWork { await $0.setEnabled(isOn) }
        }
    }

    /// Whether the history store is open, so history can be cleared. False while history is off,
    /// until the store has been opened, and if it couldn't be opened.
    var isHistoryAvailable: Bool { historyRecorder.isAvailable }

    init(
        features: [any Feature], settings: SettingsStore, sampler: Sampler,
        controller: StatusBarController, historyRecorder: HistoryRecorder
    ) {
        self.entries = Self.arrangedEntries(features, settings: settings)
        self.featurePages = Self.featurePages(features)
        self.features = features
        self.settings = settings
        self.sampler = sampler
        self.controller = controller
        self.historyRecorder = historyRecorder
        self.intervalSeconds = Int(settings.interval.components.seconds)
        self.temperatureUnit = settings.temperatureUnit
        self.keepsHistory = settings.keepsHistory
        readItemSettings()
    }

    /// Lists the features' items again, after one changed its items on its own (a device
    /// connected or went away), and re-reads their settings.
    func refreshEntries() {
        entries = Self.arrangedEntries(features, settings: settings)
        featurePages = Self.featurePages(features)
        readItemSettings()
    }

    /// Every item of the available features, in the saved menu bar order.
    private static func arrangedEntries(_ features: [any Feature], settings: SettingsStore) -> [Entry] {
        MenuBarOrder.arrange(
            features.filter(\.isAvailable).flatMap { feature in
                feature.menuBarItems.map { Entry(item: $0, feature: feature) }
            },
            id: \.id, savedOrder: settings.menuBarOrder)
    }

    /// The pages of available features none of whose items has a page of its own.
    private static func featurePages(_ features: [any Feature]) -> [(feature: any Feature, page: FeatureSettingsPage)] {
        features.filter(\.isAvailable).compactMap { feature in
            guard !feature.menuBarItems.contains(where: \.hasSettingsPage), let page = feature.settingsPage else {
                return nil
            }
            return (feature, page)
        }
    }

    /// Reads whether each listed item is shown and how it is drawn.
    private func readItemSettings() {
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

    /// Shows or hides several items at once, by id, and redraws the menu bar once. Ids of
    /// items this Mac doesn't have are ignored.
    func setEnabled(_ choices: [String: Bool]) {
        for entry in entries {
            guard let isOn = choices[entry.id] else { continue }
            settings.setEnabled(isOn, itemID: entry.id)
            enabled[entry.id] = isOn
        }
        controller.reload()
    }

    /// Moves the item with `id` to where the item `target` is, as when its row is dragged
    /// onto that row, saves the new order and redraws the menu bar. Hidden items keep
    /// their place in the order. Unknown ids are ignored.
    func moveItem(_ id: String, onto target: String) {
        reorder(MenuBarOrder.moving(id, onto: target, in: entries.map(\.id)))
    }

    /// Moves the item with `id` to `index` in the list, saves the new order and redraws
    /// the menu bar. An unknown id is ignored.
    func moveItem(_ id: String, to index: Int) {
        reorder(MenuBarOrder.moving(id, to: index, in: entries.map(\.id)))
    }

    /// Saves `moved` as the menu bar order and applies it, unless nothing changed.
    private func reorder(_ moved: [String]) {
        guard moved != entries.map(\.id) else { return }
        settings.menuBarOrder = moved
        entries = MenuBarOrder.arrange(entries, id: \.id, savedOrder: moved)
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
        let historyRecorder = historyRecorder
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
