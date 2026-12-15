import Foundation
import GaugeCore
import GaugeUI
import Observation

/// Observable front for the Combined item's settings, used by its Settings page. Every change
/// is saved at once and `onChange` applies it to the menu bar.
///
/// Only modules that are on take part: their readings are listed and drawn, and only they
/// can be stacked in the dropdown. Readings of a module that is off stay saved for when it is
/// turned on again.
@MainActor
@Observable
final class CombinedSettingsModel {
    /// Whether the Combined item is on.
    private(set) var isEnabled = false
    /// The readings the user can add, in Settings order: the chosen ones first, in their order
    /// left to right, then the rest in feature order.
    private(set) var rows: [CombinedLabelEntry] = []
    /// The ids of the chosen readings, in order.
    private(set) var includedIDs: [String] = []
    /// The modules the dropdown can stack, chosen ones first in their order.
    private(set) var dropdownRows: [any Feature] = []
    /// The ids of the modules the dropdown stacks, top to bottom.
    private(set) var dropdownIDs: [FeatureID] = []

    @ObservationIgnored private let features: [any Feature]
    @ObservationIgnored private let settings: SettingsStore
    /// Applies a saved change to the menu bar.
    @ObservationIgnored var onChange: @MainActor () -> Void = {}

    init(features: [any Feature], settings: SettingsStore) {
        self.features = features
        self.settings = settings
        addStarterReadingsIfNone()
        reload()
    }

    /// Reads everything again from the store, for example after a module was turned on or off.
    func reload() {
        isEnabled = settings.isCombinedEnabled
        let choices = CombinedLayout.choices(features: features, settings: settings)
        let saved = settings.combinedEntries.map(\.id)
        let included = saved.compactMap { id in choices.first { $0.id == id } }
        includedIDs = included.map(\.id)
        rows = included + choices.filter { !saved.contains($0.id) }
        let modules = features.filter { $0.isAvailable && settings.isModuleEnabled($0.featureID) }
        let chosen = CombinedLayout.dropdownFeatures(features: features, settings: settings)
        dropdownIDs = chosen.map(\.featureID)
        dropdownRows = chosen + modules.filter { !dropdownIDs.contains($0.featureID) }
    }

    /// The readings drawn now, for the preview.
    var labelEntries: [CombinedLabelEntry] {
        CombinedLayout.labelEntries(features: features, settings: settings)
    }

    /// Turns the Combined item on or off. Turned on with no readings saved, it starts with
    /// ``CombinedLayout/starterEntries(features:settings:)``: with none it has nothing to draw,
    /// so it would be on but missing from the menu bar.
    func setEnabled(_ isOn: Bool) {
        settings.isCombinedEnabled = isOn
        addStarterReadingsIfNone()
        apply()
    }

    /// Gives Combined its starter readings while it is on with none saved. Also run at
    /// launch, for settings saved that way before Combined started with readings.
    private func addStarterReadingsIfNone() {
        guard settings.isCombinedEnabled, settings.combinedEntries.isEmpty else { return }
        settings.combinedEntries = CombinedLayout.starterEntries(features: features, settings: settings)
    }

    /// Whether Combined is on but draws nothing (no reading chosen, or only readings of
    /// modules that are off), so the menu bar doesn't show it.
    var isOnWithoutReadings: Bool { isEnabled && labelEntries.isEmpty }

    // MARK: - Readings

    /// Whether the reading `id` is in the Combined item.
    func isIncluded(_ id: String) -> Bool { includedIDs.contains(id) }

    /// Adds the reading `entry` at the end, with the standard look, or removes it with its look.
    func setIncluded(_ isOn: Bool, entry: CombinedEntry) {
        var saved = settings.combinedEntries.filter { $0 != entry }
        settings.removeCombinedEntrySettings(entryID: entry.id)
        if isOn { saved.append(entry) }
        settings.combinedEntries = saved
        apply()
    }

    /// Moves rows as a list's drag does; only the order of the chosen readings is saved.
    func moveRows(fromOffsets source: IndexSet, toOffset destination: Int) {
        var moved = rows.map(\.id)
        moved.move(fromOffsets: source, toOffset: destination)
        saveEntryOrder(moved.filter(includedIDs.contains))
    }

    /// Moves the chosen reading `id` one place left (`-1`) or right (`1`), for VoiceOver.
    func moveEntry(_ id: String, by offset: Int) {
        saveEntryOrder(Self.moving(id, by: offset, in: includedIDs))
    }

    private func saveEntryOrder(_ ids: [String]) {
        let saved = settings.combinedEntries
        let listed = ids.compactMap { id in saved.first { $0.id == id } }
        settings.combinedEntries = listed + saved.filter { !ids.contains($0.id) }
        apply()
    }

    // MARK: - Dropdown

    /// Stacks the module `id` in the dropdown (at the bottom), or takes it out.
    func setDropdownIncluded(_ isOn: Bool, featureID id: FeatureID) {
        let others = dropdownIDs.filter { $0 != id }
        saveDropdown(isOn ? others + [id] : others)
    }

    /// Moves dropdown rows as a list's drag does; only the chosen modules' order is saved.
    func moveDropdownRows(fromOffsets source: IndexSet, toOffset destination: Int) {
        var moved = dropdownRows.map(\.featureID)
        moved.move(fromOffsets: source, toOffset: destination)
        saveDropdown(moved.filter(dropdownIDs.contains))
    }

    /// Moves the chosen module `id` one place up (`-1`) or down (`1`), for VoiceOver.
    func moveDropdownModule(_ id: FeatureID, by offset: Int) {
        saveDropdown(Self.moving(id, by: offset, in: dropdownIDs))
    }

    private func saveDropdown(_ ids: [FeatureID]) {
        settings.combinedDropdownModules = ids
        apply()
    }

    // MARK: - Reading options

    /// How the reading `id` is drawn; nil when it isn't a reading of a module that is on.
    func options(entryID id: String) -> MenuBarOptions? {
        rows.first { $0.id == id }?.options
    }

    /// Shows or hides the value next to the reading's graph or meter.
    func setShowValue(_ isOn: Bool, entryID id: String) {
        settings.setCombinedShowValue(isOn, entryID: id)
        apply()
    }

    /// Changes the reading's colour, graph width or text.
    func setAppearance(_ appearance: MenuBarAppearance, entryID id: String) {
        settings.setCombinedAppearance(appearance, entryID: id)
        apply()
    }

    /// Puts the reading's value, colour, width and text back to the defaults.
    func resetOptions(entryID id: String) {
        settings.removeCombinedEntrySettings(entryID: id)
        apply()
    }

    private func apply() {
        reload()
        onChange()
    }

    /// `ids` with `id` moved `offset` places, clamped to the list.
    static func moving<ID: Equatable>(_ id: ID, by offset: Int, in ids: [ID]) -> [ID] {
        guard let index = ids.firstIndex(of: id) else { return ids }
        var moved = ids
        moved.remove(at: index)
        moved.insert(id, at: min(max(index + offset, 0), moved.count))
        return moved
    }
}
