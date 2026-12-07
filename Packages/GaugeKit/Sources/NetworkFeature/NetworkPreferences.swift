import Foundation
import Observation

/// The Network dropdown's options, stored in `UserDefaults`.
///
/// Keys never change once shipped: `network.showWiFiName` and `network.showInactiveAdapters`.
/// Owned by the monitor, passed to the detail and settings views; the monitor reacts to
/// changes through ``onChange``.
@MainActor
@Observable
final class NetworkPreferences {
    private enum Key {
        static let showWiFiName = "network.showWiFiName"
        static let showInactiveAdapters = "network.showInactiveAdapters"
    }

    /// Whether the dropdown shows the Wi-Fi network name. Off by default: turning it on is
    /// the only thing that asks for Location permission, which macOS requires to reveal it.
    var showWiFiName: Bool {
        didSet {
            defaults.set(showWiFiName, forKey: Key.showWiFiName)
            onChange?()
        }
    }

    /// Whether the Interfaces tile lists adapters that aren't connected.
    var showInactiveAdapters: Bool {
        didSet {
            defaults.set(showInactiveAdapters, forKey: Key.showInactiveAdapters)
            onChange?()
        }
    }

    /// Called after every stored change, once the new value is readable.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    @ObservationIgnored private let defaults: UserDefaults

    /// Loads the options from `defaults`, falling back to the defaults for missing values.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.showWiFiName = defaults.object(forKey: Key.showWiFiName) as? Bool ?? false
        self.showInactiveAdapters = defaults.object(forKey: Key.showInactiveAdapters) as? Bool ?? true
    }
}
