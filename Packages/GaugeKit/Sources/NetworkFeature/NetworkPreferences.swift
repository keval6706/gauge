import Foundation
import GaugeCore
import Observation

/// The Network dropdown's options, stored in `UserDefaults`.
///
/// Keys never change once shipped: `network.showWiFiName`, `network.showInactiveAdapters`,
/// `network.showPublicAddress` and `network.publicAddressService`.
/// Owned by the monitor, passed to the detail and settings views; the monitor reacts to
/// changes through ``onChange``.
@MainActor
@Observable
final class NetworkPreferences {
    private enum Key {
        static let showWiFiName = "network.showWiFiName"
        static let showInactiveAdapters = "network.showInactiveAdapters"
        static let showPublicAddress = "network.showPublicAddress"
        static let publicAddressService = "network.publicAddressService"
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

    /// Whether the dropdown shows the public IPv4 and IPv6 addresses. Off by default: it is
    /// the only option that sends requests, to ``publicAddressService``, every 10 minutes and
    /// after a network change while it is on.
    var showPublicAddress: Bool {
        didSet {
            defaults.set(showPublicAddress, forKey: Key.showPublicAddress)
            onChange?()
        }
    }

    /// The service the public address is asked of: freeipapi.com by default. An unknown
    /// stored value reads as the default.
    var publicAddressService: PublicAddressService {
        didSet {
            defaults.set(publicAddressService.rawValue, forKey: Key.publicAddressService)
            onChange?()
        }
    }

    /// Called after every stored change, once the new value is readable.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    @ObservationIgnored private let defaults: UserDefaults

    /// Loads the options from `defaults`, falling back to the defaults for missing values.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.showWiFiName = defaults.flag(forKey: Key.showWiFiName, default: false)
        self.showInactiveAdapters = defaults.flag(forKey: Key.showInactiveAdapters, default: true)
        self.showPublicAddress = defaults.flag(forKey: Key.showPublicAddress, default: false)
        self.publicAddressService =
            defaults.string(forKey: Key.publicAddressService).flatMap(PublicAddressService.init(rawValue:))
            ?? .freeIPAPI
    }
}
