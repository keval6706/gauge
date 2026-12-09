// Hand-written over the SystemConfiguration dynamic store: no maintained Swift library reads it.
import Foundation
import SystemConfiguration

/// One network service's addresses as the dynamic store reports them
/// (`State:/Network/Service/<id>/IPv4` and `…/IPv6`).
public struct ServiceAddressState: Sendable, Equatable {
    /// The service's identifier, a UUID string.
    public var serviceID: String
    /// The BSD name of the interface it runs on, for example "en0" or "utun3".
    public var interfaceName: String?
    /// Its IPv4 addresses.
    public var ipv4: [String]
    /// Its IPv6 addresses, link-local ones included.
    public var ipv6: [String]
    /// Its IPv4 router, if any.
    public var ipv4Router: String?
    /// Its IPv6 router, if any.
    public var ipv6Router: String?
    /// Whether the service asks to carry all traffic (`OverridePrimary`), as full-tunnel VPNs do.
    public var overridesPrimary: Bool
    /// Whether the service may never become the default route (`PrimaryRank` is `Scoped` or
    /// `Never`), as the system's own tunnels for iCloud and similar are.
    public var isScoped: Bool

    /// Creates a service state.
    public init(
        serviceID: String, interfaceName: String?, ipv4: [String] = [], ipv6: [String] = [],
        ipv4Router: String? = nil, ipv6Router: String? = nil, overridesPrimary: Bool = false, isScoped: Bool = false
    ) {
        self.serviceID = serviceID
        self.interfaceName = interfaceName
        self.ipv4 = ipv4
        self.ipv6 = ipv6
        self.ipv4Router = ipv4Router
        self.ipv6Router = ipv6Router
        self.overridesPrimary = overridesPrimary
        self.isScoped = isScoped
    }
}

/// The routing state at one instant: the primary interface and service, the routers, the DNS
/// servers and every service's addresses, from the SystemConfiguration dynamic store.
///
/// Every key read is a public SystemConfiguration schema key (`PrimaryInterface`,
/// `PrimaryService`, `Router`, `Addresses`, `InterfaceName`, `ServerAddresses`,
/// `OverridePrimary`, `PrimaryRank`), so nothing here is undocumented.
public struct NetworkConfiguration: Sendable, Equatable {
    /// The BSD name of the interface the system routes through by default.
    public var primaryInterface: String?
    /// The identifier of the service the system routes through by default.
    public var primaryService: String?
    /// The default IPv4 router.
    public var ipv4Router: String?
    /// The default IPv6 router (often link-local).
    public var ipv6Router: String?
    /// The DNS servers in use, in order.
    public var dnsServers: [String]
    /// Every service with addresses, ordered by identifier.
    public var services: [ServiceAddressState]

    /// Nothing connected.
    public static let empty = NetworkConfiguration(
        primaryInterface: nil, primaryService: nil, ipv4Router: nil, ipv6Router: nil, dnsServers: [], services: [])

    /// Creates a configuration.
    public init(
        primaryInterface: String?, primaryService: String?, ipv4Router: String?, ipv6Router: String?,
        dnsServers: [String], services: [ServiceAddressState]
    ) {
        self.primaryInterface = primaryInterface
        self.primaryService = primaryService
        self.ipv4Router = ipv4Router
        self.ipv6Router = ipv6Router
        self.dnsServers = dnsServers
        self.services = services
    }

    /// The primary service's addresses: the service named primary, else the first on the
    /// primary interface.
    public var primaryServiceState: ServiceAddressState? {
        services.first { $0.serviceID == primaryService }
            ?? services.first { $0.interfaceName != nil && $0.interfaceName == primaryInterface }
    }

    /// The tunnel interface a VPN routes through, or `nil` when no VPN is connected.
    ///
    /// A heuristic, since macOS has no public "VPN is on" flag: a VPN is connected when the
    /// primary interface is a tunnel (`utun*`, `ipsec*` or `ppp*`), or when a tunnel's
    /// service may carry the default route (its `PrimaryRank` isn't `Scoped` or `Never`)
    /// and either overrides the primary service or has a routable address (IPv4, or IPv6
    /// that isn't link-local). The system keeps several idle `utun` interfaces for iCloud
    /// and similar; their services are scoped and have only link-local addresses, so they
    /// never count.
    public var vpnInterface: String? {
        if let primaryInterface, Self.isTunnel(primaryInterface) { return primaryInterface }
        let vpn = services.first { service in
            guard let name = service.interfaceName, Self.isTunnel(name), !service.isScoped else { return false }
            return service.overridesPrimary || !service.ipv4.isEmpty
                || service.ipv6.contains { !NetworkConfiguration.isLinkLocal($0) }
        }
        return vpn?.interfaceName
    }

    /// Whether `name` is a tunnel interface a VPN uses.
    public static func isTunnel(_ name: String) -> Bool {
        ["utun", "ipsec", "ppp"].contains { name.hasPrefix($0) }
    }

    /// Whether `address` is an IPv6 link-local address (`fe80::/10`).
    public static func isLinkLocal(_ address: String) -> Bool {
        address.lowercased().hasPrefix("fe80:")
    }
}

/// Reads ``NetworkConfiguration`` from the dynamic store.
///
/// Purely local: these calls read the configuration daemon's state and send no traffic.
public enum DynamicStoreNetwork {
    static let globalIPv4Key = "State:/Network/Global/IPv4"
    static let globalIPv6Key = "State:/Network/Global/IPv6"
    static let globalDNSKey = "State:/Network/Global/DNS"
    private static let servicePrefix = "State:/Network/Service/"
    private static let storeName = "Gauge"

    /// The keys whose changes mean the routing changed.
    public static let watchedKeys = [globalIPv4Key, globalIPv6Key, globalDNSKey]
    /// The key patterns whose changes mean the routing or the Wi-Fi network changed.
    public static let watchedPatterns = [
        "^State:/Network/Service/[^/]+/IPv4$", "^State:/Network/Service/[^/]+/IPv6$",
        "^State:/Network/Interface/[^/]+/AirPort$",
    ]
    /// The key patterns read for the services' state.
    static let servicePatterns = [
        "^State:/Network/Service/[^/]+$", "^State:/Network/Service/[^/]+/IPv4$",
        "^State:/Network/Service/[^/]+/IPv6$",
    ]

    /// The current configuration; ``NetworkConfiguration/empty`` if the store can't be read.
    public static func current() -> NetworkConfiguration {
        guard let store = SCDynamicStoreCreate(nil, storeName as CFString, nil, nil),
            let values = SCDynamicStoreCopyMultiple(
                store, watchedKeys as CFArray, servicePatterns as CFArray) as? [String: Any]
        else { return .empty }
        return parse(values)
    }

    /// The configuration described by dynamic store `values`, keyed by store key. Values of
    /// the wrong type are ignored.
    public static func parse(_ values: [String: Any]) -> NetworkConfiguration {
        let ipv4 = values[globalIPv4Key] as? [String: Any] ?? [:]
        let ipv6 = values[globalIPv6Key] as? [String: Any] ?? [:]
        let dns = values[globalDNSKey] as? [String: Any] ?? [:]
        return NetworkConfiguration(
            primaryInterface: text(ipv4["PrimaryInterface"]) ?? text(ipv6["PrimaryInterface"]),
            primaryService: text(ipv4["PrimaryService"]) ?? text(ipv6["PrimaryService"]),
            ipv4Router: text(ipv4["Router"]), ipv6Router: text(ipv6["Router"]),
            dnsServers: texts(dns["ServerAddresses"]), services: services(values))
    }

    private static func services(_ values: [String: Any]) -> [ServiceAddressState] {
        let ids = Set(values.keys.compactMap(serviceID))
        return ids.sorted().compactMap { id in
            let root = values[servicePrefix + id] as? [String: Any] ?? [:]
            let ipv4 = values[servicePrefix + id + "/IPv4"] as? [String: Any]
            let ipv6 = values[servicePrefix + id + "/IPv6"] as? [String: Any]
            guard ipv4 != nil || ipv6 != nil else { return nil }
            let rank = text(root["PrimaryRank"])
            return ServiceAddressState(
                serviceID: id, interfaceName: text(ipv4?["InterfaceName"]) ?? text(ipv6?["InterfaceName"]),
                ipv4: texts(ipv4?["Addresses"]), ipv6: texts(ipv6?["Addresses"]),
                ipv4Router: text(ipv4?["Router"]), ipv6Router: text(ipv6?["Router"]),
                overridesPrimary: flag(ipv4?["OverridePrimary"]) || flag(ipv6?["OverridePrimary"]),
                isScoped: rank == "Scoped" || rank == "Never")
        }
    }

    /// The service identifier in a `State:/Network/Service/<id>[/…]` key.
    private static func serviceID(_ key: String) -> String? {
        guard key.hasPrefix(servicePrefix) else { return nil }
        let id = key.dropFirst(servicePrefix.count).split(separator: "/").first.map(String.init)
        return id.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func text(_ value: Any?) -> String? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        return text
    }

    private static func texts(_ value: Any?) -> [String] {
        (value as? [Any] ?? []).compactMap(text)
    }

    private static func flag(_ value: Any?) -> Bool {
        (value as? NSNumber)?.boolValue ?? false
    }
}
