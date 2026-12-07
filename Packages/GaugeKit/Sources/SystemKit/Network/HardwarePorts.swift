// Hand-written over SystemConfiguration: no maintained Swift library wraps hardware ports.
import Foundation
import SystemConfiguration

/// A hardware network port as System Settings names it, for example "Wi-Fi" on en0.
public struct HardwarePort: Sendable, Equatable {
    /// What kind of hardware the port is.
    public enum Kind: Sendable {
        /// An IEEE 802.11 (Wi-Fi) interface.
        case wifi
        /// A wired Ethernet interface, including USB and Thunderbolt adapters.
        case ethernet
        /// Anything else, such as a bridge or Bluetooth PAN.
        case other
    }

    /// The BSD interface name, for example "en0".
    public var bsdName: String
    /// The localized name System Settings shows, for example "Wi-Fi".
    public var displayName: String
    /// The kind of port.
    public var kind: Kind
    /// Whether the port backs a network service that System Settings › Network lists: one
    /// in the current set, not hidden, and not a member of a bridge. Apple Silicon Macs
    /// have Ethernet-typed ports that fail this, such as the hidden "Ethernet Adapter (en4)"
    /// and the Thunderbolt Bridge members "Thunderbolt 1–3".
    public var hasNetworkService: Bool

    /// Creates a port.
    public init(bsdName: String, displayName: String, kind: Kind, hasNetworkService: Bool = true) {
        self.bsdName = bsdName
        self.displayName = displayName
        self.kind = kind
        self.hasNetworkService = hasNetworkService
    }
}

/// The machine's hardware network ports and its primary interface, from SystemConfiguration.
///
/// Purely local: these calls read the configuration daemon's state and send no traffic.
public enum HardwarePorts {
    private static let ipv4StateKey = "State:/Network/Global/IPv4"
    private static let ipv6StateKey = "State:/Network/Global/IPv6"
    private static let primaryInterfaceKey = "PrimaryInterface"
    private static let storeName = "Gauge"

    /// Every port that has a BSD name, each listed once, marked with whether it backs a
    /// listed network service (see ``NetworkServices``).
    public static func all() -> [HardwarePort] {
        guard let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return [] }
        let serviceNames = NetworkServices.listedInterfaceNames()
        var seen: Set<String> = []
        return interfaces.compactMap { interface in
            guard let bsdName = SCNetworkInterfaceGetBSDName(interface) as String?, !bsdName.isEmpty,
                seen.insert(bsdName).inserted
            else { return nil }
            let displayName = SCNetworkInterfaceGetLocalizedDisplayName(interface) as String?
            return HardwarePort(
                bsdName: bsdName, displayName: displayName.flatMap { $0.isEmpty ? nil : $0 } ?? bsdName,
                kind: kind(of: interface), hasNetworkService: serviceNames.contains(bsdName))
        }
    }

    /// The BSD name of the interface the system routes through by default, or `nil` when
    /// nothing is connected. Prefers IPv4's primary interface, falling back to IPv6's.
    public static func primaryInterfaceName() -> String? {
        guard let store = SCDynamicStoreCreate(nil, storeName as CFString, nil, nil) else { return nil }
        for key in [ipv4StateKey, ipv6StateKey] {
            if let state = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
                let name = state[primaryInterfaceKey] as? String, !name.isEmpty
            {
                return name
            }
        }
        return nil
    }

    private static func kind(of interface: SCNetworkInterface) -> HardwarePort.Kind {
        guard let type = SCNetworkInterfaceGetInterfaceType(interface) else { return .other }
        if CFEqual(type, kSCNetworkInterfaceTypeIEEE80211) { return .wifi }
        if CFEqual(type, kSCNetworkInterfaceTypeEthernet) { return .ethernet }
        return .other
    }
}
