import Foundation
import GaugeCore
import Observation

/// How the Disk dropdown shows read and write activity. Stored raw values never change.
enum DiskActivityMode: String, CaseIterable, Sendable {
    /// One read and one write rate for every drive together, as before.
    case total
    /// A read and write rate for each physical drive.
    case perDisk
}

/// The Disk options, stored in `UserDefaults`.
///
/// Keys never change once shipped: `disk.countsPurgeableAsFree`, `disk.showRemovable`,
/// `disk.showNetwork`, `disk.showNotMounted`, `disk.activityMode` and `disk.knownVolumes`.
/// Copies `MemoryPreferences`.
@MainActor
@Observable
final class DiskPreferences {
    private enum Key {
        static let countsPurgeableAsFree = "disk.countsPurgeableAsFree"
        static let showRemovable = "disk.showRemovable"
        static let showNetwork = "disk.showNetwork"
        static let showNotMounted = "disk.showNotMounted"
        static let activityMode = "disk.activityMode"
        static let knownVolumes = "disk.knownVolumes"
    }

    /// Whether purgeable space counts as free, as Finder counts it. On by default, as before.
    var countsPurgeableAsFree: Bool {
        didSet { store(countsPurgeableAsFree, Key.countsPurgeableAsFree) }
    }

    /// Whether the dropdown lists removable media. On by default.
    var showsRemovable: Bool {
        didSet { store(showsRemovable, Key.showRemovable) }
    }

    /// Whether the dropdown lists network shares. On by default.
    var showsNetwork: Bool {
        didSet { store(showsNetwork, Key.showNetwork) }
    }

    /// Whether the dropdown lists attached volumes that aren't mounted. Off by default.
    var showsNotMounted: Bool {
        didSet { store(showsNotMounted, Key.showNotMounted) }
    }

    /// How the dropdown shows activity: in total by default.
    var activityMode: DiskActivityMode {
        didSet { store(activityMode.rawValue, Key.activityMode) }
    }

    /// The names of volumes seen with a UUID, by UUID, so a volume chosen for the menu bar
    /// can be named while it isn't mounted. Empty when unset or unreadable.
    var knownVolumes: [String: String] {
        didSet {
            guard let data = try? JSONEncoder().encode(knownVolumes) else { return }
            store(data, Key.knownVolumes)
        }
    }

    /// Called after every stored change, once the new value is readable.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    @ObservationIgnored private let defaults: UserDefaults

    /// Loads the options from `defaults`, falling back to the defaults for missing or invalid values.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        countsPurgeableAsFree = defaults.flag(forKey: Key.countsPurgeableAsFree, default: true)
        showsRemovable = defaults.flag(forKey: Key.showRemovable, default: true)
        showsNetwork = defaults.flag(forKey: Key.showNetwork, default: true)
        showsNotMounted = defaults.flag(forKey: Key.showNotMounted, default: false)
        activityMode = defaults.string(forKey: Key.activityMode).flatMap(DiskActivityMode.init(rawValue:)) ?? .total
        knownVolumes =
            defaults.data(forKey: Key.knownVolumes).flatMap {
                try? JSONDecoder().decode([String: String].self, from: $0)
            } ?? [:]
    }

    private func store(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }
}
