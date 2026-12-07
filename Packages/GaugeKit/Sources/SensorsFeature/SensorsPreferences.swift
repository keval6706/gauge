import Foundation
import GaugeCore
import Observation

/// The Sensors dropdown's options, stored in `UserDefaults`.
///
/// Keys never change once shipped: `sensors.hiddenGroups` (an array of category raw
/// values) and `sensors.showFans`.
@MainActor
@Observable
final class SensorsPreferences {
    private enum Key {
        static let hiddenGroups = "sensors.hiddenGroups"
        static let showFans = "sensors.showFans"
    }

    /// The categories the Temperatures tile leaves out.
    var hiddenGroups: Set<SensorCategory> {
        didSet {
            defaults.set(hiddenGroups.map(\.rawValue).sorted(), forKey: Key.hiddenGroups)
            onChange?()
        }
    }

    /// Whether the dropdown shows the Fans tile.
    var showFans: Bool {
        didSet {
            defaults.set(showFans, forKey: Key.showFans)
            onChange?()
        }
    }

    /// Called after every stored change, once the new value is readable.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    @ObservationIgnored private let defaults: UserDefaults

    /// Loads the options from `defaults`: every group shown and fans on unless stored
    /// otherwise. Unknown category names are ignored.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.stringArray(forKey: Key.hiddenGroups) ?? []
        self.hiddenGroups = Set(stored.compactMap(SensorCategory.init(rawValue:)))
        self.showFans = defaults.flag(forKey: Key.showFans, default: true)
    }
}
