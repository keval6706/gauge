// Hand-written over SystemConfiguration preferences: no maintained Swift library reads them.
import Foundation
import SystemConfiguration

/// The network services System Settings › Network lists, read from the current set.
///
/// Read-only and local: it opens the SystemConfiguration preferences without locking or
/// writing them, and sends no traffic.
public enum NetworkServices {
    /// One service's interface as stored in the preferences.
    struct ServiceInterface: Equatable {
        /// The BSD name of the interface the service runs on.
        var bsdName: String
        /// Whether the service is hidden from System Settings (`HiddenConfiguration`),
        /// as the Ethernet-typed `anpi`-backed ports on Apple Silicon are.
        var isHidden: Bool
    }

    private static let preferencesName = "Gauge"
    private static let servicesPath = "/NetworkServices"
    private static let interfaceKey = "Interface"
    private static let hiddenKey = "HiddenConfiguration"
    private static let virtualInterfacesKey = "VirtualNetworkInterfaces"
    private static let bridgeKey = "Bridge"
    private static let bridgeMembersKey = "Interfaces"

    /// BSD names of interfaces that back a listed service in the current set; empty when
    /// the preferences can't be read.
    public static func listedInterfaceNames() -> Set<String> {
        guard let preferences = SCPreferencesCreate(nil, preferencesName as CFString, nil),
            let set = SCNetworkSetCopyCurrent(preferences),
            let services = SCNetworkSetCopyServices(set) as? [SCNetworkService]
        else { return [] }
        let interfaces = services.compactMap { serviceInterface($0, preferences: preferences) }
        return listedNames(interfaces, bridgeMembers: bridgeMembers(preferences))
    }

    /// The names of `interfaces` that are not hidden and not bridge members.
    static func listedNames(_ interfaces: [ServiceInterface], bridgeMembers: Set<String>) -> Set<String> {
        Set(interfaces.filter { !$0.isHidden && !bridgeMembers.contains($0.bsdName) }.map(\.bsdName))
    }

    private static func serviceInterface(
        _ service: SCNetworkService, preferences: SCPreferences
    ) -> ServiceInterface? {
        guard let interface = SCNetworkServiceGetInterface(service),
            let bsdName = SCNetworkInterfaceGetBSDName(interface) as String?, !bsdName.isEmpty
        else { return nil }
        var isHidden = false
        if let serviceID = SCNetworkServiceGetServiceID(service) as String? {
            let path = "\(servicesPath)/\(serviceID)/\(interfaceKey)" as CFString
            let stored = SCPreferencesPathGetValue(preferences, path) as? [String: Any]
            isHidden = (stored?[hiddenKey] as? NSNumber)?.boolValue ?? false
        }
        return ServiceInterface(bsdName: bsdName, isHidden: isHidden)
    }

    /// Interfaces enslaved to a bridge, such as Thunderbolt 1–3 in the Thunderbolt Bridge.
    private static func bridgeMembers(_ preferences: SCPreferences) -> Set<String> {
        let virtual = SCPreferencesGetValue(preferences, virtualInterfacesKey as CFString) as? [String: Any]
        let bridges = virtual?[bridgeKey] as? [String: [String: Any]] ?? [:]
        return Set(bridges.values.flatMap { $0[bridgeMembersKey] as? [String] ?? [] })
    }
}
