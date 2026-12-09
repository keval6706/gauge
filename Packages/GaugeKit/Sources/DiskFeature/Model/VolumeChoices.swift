import Foundation
import GaugeCore
import Observation

/// Which volumes have a menu bar item of their own, and the names of volumes seen.
///
/// The startup volume's item is the feature's `disk` item; any other volume with a UUID can
/// have one, `disk.volume.<uuid>`, chosen when that item is enabled. Names are remembered
/// in ``DiskPreferences/knownVolumes``, like the Battery feature's known devices, so a
/// chosen volume keeps its name while it isn't mounted.
@MainActor
@Observable
final class VolumeChoices {
    /// The most volumes remembered at once. Past it, volumes that are neither mounted nor
    /// chosen are forgotten, so the saved list can't grow for good.
    static let maxRemembered = 32
    /// The startup volume's item id.
    static let startupItemID = "disk"
    private static let itemPrefix = "disk.volume."

    /// Called when a volume is chosen or no longer chosen, or the startup item turned on or off.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let preferences: DiskPreferences
    /// Bumped by every change of choice, so views reading the choices update.
    private var choiceStamp = 0

    init(settings: SettingsStore, preferences: DiskPreferences) {
        self.settings = settings
        self.preferences = preferences
    }

    /// The menu bar item id of the volume with `uuid`.
    static func itemID(_ uuid: String) -> String { itemPrefix + uuid }

    /// The volume UUID in a volume item's id; `nil` for any other id.
    static func uuid(fromItemID itemID: String) -> String? {
        itemID.hasPrefix(itemPrefix) ? String(itemID.dropFirst(itemPrefix.count)) : nil
    }

    /// UUIDs of the chosen volumes that have a remembered name, sorted by name.
    var chosenIDs: [String] {
        _ = choiceStamp
        return preferences.knownVolumes
            .filter { isChosen($0.key) }
            .sorted { lhs, rhs in
                let order = lhs.value.localizedStandardCompare(rhs.value)
                return order == .orderedSame ? lhs.key < rhs.key : order == .orderedAscending
            }
            .map(\.key)
    }

    /// The remembered name of the volume with `uuid`.
    func name(_ uuid: String) -> String? { preferences.knownVolumes[uuid] }

    /// Whether the volume with `uuid` has its own menu bar item.
    func isChosen(_ uuid: String) -> Bool {
        _ = choiceStamp
        return settings.isEnabled(itemID: Self.itemID(uuid), default: false)
    }

    /// Gives the volume with `uuid` its own menu bar item, or takes it away.
    func setChosen(_ isOn: Bool, _ uuid: String) {
        guard isChosen(uuid) != isOn else { return }
        settings.setEnabled(isOn, itemID: Self.itemID(uuid))
        didChange()
    }

    /// Whether the startup volume's `disk` item is in the menu bar.
    var showsStartup: Bool {
        get {
            _ = choiceStamp
            return settings.isEnabled(itemID: Self.startupItemID, default: false)
        }
        set {
            guard showsStartup != newValue else { return }
            settings.setEnabled(newValue, itemID: Self.startupItemID)
            didChange()
        }
    }

    /// Saves the name of every listed volume with a UUID (not the startup volume, whose item
    /// is `disk`), and forgets the oldest-sorting unused ones past ``maxRemembered``.
    /// Returns whether a name was added or changed.
    @discardableResult
    func remember(_ volumes: [Volume]) -> Bool {
        let saved = preferences.knownVolumes
        var known = saved
        for volume in volumes where !volume.isStartup {
            if let uuid = volume.uuid { known[uuid] = volume.name }
        }
        let renamed = known.contains { saved[$0.key] != $0.value }
        let excess = known.count - Self.maxRemembered
        if excess > 0 {
            let listed = Set(volumes.compactMap(\.uuid))
            let unused = known.keys.filter { !listed.contains($0) && !isChosen($0) }.sorted()
            for uuid in unused.prefix(excess) { known[uuid] = nil }
        }
        if known != saved { preferences.knownVolumes = known }
        return renamed
    }

    private func didChange() {
        choiceStamp += 1
        onChange?()
    }
}

/// One row of the "Disks in the Menu Bar" list.
struct VolumeChoiceRow: Identifiable, Equatable {
    /// The volume UUID, or ``VolumeChoiceRows/startupRowID`` for the startup volume.
    let id: String
    let name: String
    /// Whether the volume is mounted now.
    let isMounted: Bool
}

/// Which volumes the "Disks in the Menu Bar" list offers.
@MainActor
enum VolumeChoiceRows {
    /// The startup volume's row id.
    static let startupRowID = "startup"

    /// The startup volume first, then every listed volume with a UUID and every chosen one
    /// (named from what was remembered while it isn't mounted), sorted by name so a row never
    /// moves when its switch changes.
    static func rows(volumes: [Volume], choices: VolumeChoices) -> [VolumeChoiceRow] {
        var rows: [String: VolumeChoiceRow] = [:]
        for uuid in choices.chosenIDs {
            rows[uuid] = VolumeChoiceRow(id: uuid, name: choices.name(uuid) ?? uuid, isMounted: false)
        }
        for volume in volumes where !volume.isStartup {
            guard let uuid = volume.uuid else { continue }
            rows[uuid] = VolumeChoiceRow(id: uuid, name: volume.name, isMounted: true)
        }
        let startupName =
            volumes.first(where: \.isStartup)?.name ?? String(localized: "Startup Disk", bundle: .module)
        let startup = VolumeChoiceRow(id: startupRowID, name: startupName, isMounted: true)
        return [startup]
            + rows.values.sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
            }
    }
}
