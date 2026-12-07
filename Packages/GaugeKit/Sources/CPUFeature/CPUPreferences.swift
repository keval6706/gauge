import Foundation
import Observation

/// The CPU dropdown's options, stored in `UserDefaults`.
///
/// Keys never change once shipped: `cpu.showCores` and `cpu.topProcessCount`.
@MainActor
@Observable
final class CPUPreferences {
    /// The process counts the "Top processes" picker offers; 0 hides the tile.
    static let topProcessCountChoices = [0, 3, 5, 10]

    private enum Key {
        static let showCores = "cpu.showCores"
        static let topProcessCount = "cpu.topProcessCount"
    }

    private static let defaultTopProcessCount = 5

    /// Whether the dropdown shows the Cores tile.
    var showCores: Bool {
        didSet { defaults.set(showCores, forKey: Key.showCores) }
    }

    /// How many processes the Top Processes tile lists; 0 hides the tile and stops
    /// process sampling. Values outside ``topProcessCountChoices`` are ignored.
    var topProcessCount: Int {
        didSet {
            guard Self.topProcessCountChoices.contains(topProcessCount) else {
                topProcessCount = oldValue
                return
            }
            defaults.set(topProcessCount, forKey: Key.topProcessCount)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults

    /// Loads the options from `defaults`, falling back to the defaults for missing or invalid values.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.showCores = defaults.object(forKey: Key.showCores) as? Bool ?? true
        let storedCount = defaults.object(forKey: Key.topProcessCount) as? Int
        self.topProcessCount =
            storedCount.flatMap { Self.topProcessCountChoices.contains($0) ? $0 : nil }
            ?? Self.defaultTopProcessCount
    }
}
