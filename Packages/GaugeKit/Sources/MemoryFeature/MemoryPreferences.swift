import Foundation
import Observation

/// The Memory dropdown's options, stored in `UserDefaults`.
///
/// The key never changes once shipped: `memory.topProcessCount`. Copies `CPUPreferences`.
@MainActor
@Observable
final class MemoryPreferences {
    /// The process counts the "Top processes" picker offers; 0 hides the tile.
    static let topProcessCountChoices = [0, 3, 5, 10]

    private enum Key {
        static let topProcessCount = "memory.topProcessCount"
    }

    private static let defaultTopProcessCount = 5

    /// How many processes the Top Processes tile lists; 0 hides the tile and stops
    /// process sampling. Values outside ``topProcessCountChoices`` are ignored.
    var topProcessCount: Int {
        get { storedTopProcessCount }
        set {
            guard Self.topProcessCountChoices.contains(newValue) else { return }
            storedTopProcessCount = newValue
            defaults.set(newValue, forKey: Key.topProcessCount)
            onChange?()
        }
    }

    /// Called after every stored change, once the new value is readable. The owning
    /// monitor sets it to apply options that affect sampling; views just observe.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    /// Backing storage, so `topProcessCount` validates before anything is stored.
    private var storedTopProcessCount: Int
    @ObservationIgnored private let defaults: UserDefaults

    /// Loads the options from `defaults`, falling back to the defaults for missing or invalid values.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedCount = defaults.object(forKey: Key.topProcessCount) as? Int
        self.storedTopProcessCount =
            storedCount.flatMap { Self.topProcessCountChoices.contains($0) ? $0 : nil }
            ?? Self.defaultTopProcessCount
    }
}
