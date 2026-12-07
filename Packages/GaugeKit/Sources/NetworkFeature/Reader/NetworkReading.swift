import GaugeCore
import SystemKit
import os

/// The network interfaces, hardware ports and Wi-Fi state captured at one instant.
///
/// A snapshot on its own says nothing about rates; the calculator compares two of them.
public struct NetworkSnapshot: Sendable, Equatable {
    /// Every interface with its cumulative counters and addresses.
    public let interfaces: [InterfaceRecord]
    /// The hardware ports, which say which interfaces are Wi-Fi or Ethernet.
    public let ports: [HardwarePort]
    /// The BSD name of the interface the system routes through by default, if any. Read
    /// only with the Wi-Fi state (while the dropdown is open), since only the dropdown uses it.
    public let primaryInterface: String?
    /// The Wi-Fi state; `nil` when not requested or when there is no Wi-Fi interface.
    public let wifi: WiFiState?
    /// When the snapshot was taken.
    public let timestamp: ContinuousClock.Instant

    /// Creates a snapshot.
    public init(
        interfaces: [InterfaceRecord], ports: [HardwarePort], primaryInterface: String?, wifi: WiFiState?,
        timestamp: ContinuousClock.Instant
    ) {
        self.interfaces = interfaces
        self.ports = ports
        self.primaryInterface = primaryInterface
        self.wifi = wifi
        self.timestamp = timestamp
    }
}

/// A source of network snapshots.
///
/// The model talks to this protocol rather than to `SystemKit` directly, so tests can
/// substitute a scripted reader. Implementations may block; callers run them off the main actor.
public protocol NetworkReading: Sendable {
    /// Captures the current counters, including the Wi-Fi state when `includeWiFi` is true.
    func read(includeWiFi: Bool) throws -> NetworkSnapshot
}

/// Reads live interface counters, hardware ports and Wi-Fi state via `SystemKit`.
///
/// Everything it reads is local; it sends no network traffic.
public final class SystemNetworkReader: NetworkReading {
    /// The cached port list and the interface names present when it was read.
    private struct PortCache {
        var ports: [HardwarePort]
        var knownNames: Set<String>
    }

    private static let logger = Log.logger(category: "network")

    /// Hardware ports change only when an adapter is plugged in, so they are cached.
    private let cache = OSAllocatedUnfairLock<PortCache?>(initialState: nil)

    /// Creates a reader.
    public init() {}

    /// Captures every interface and, if requested, the Wi-Fi state.
    ///
    /// The port list is refreshed when an interface appears that wasn't there at the last
    /// refresh, and on every read with `includeWiFi` (the dropdown is open).
    public func read(includeWiFi: Bool) throws -> NetworkSnapshot {
        let interfaces = try NetworkInterfaces.current()
        return NetworkSnapshot(
            interfaces: interfaces, ports: ports(for: interfaces, refresh: includeWiFi),
            primaryInterface: includeWiFi ? HardwarePorts.primaryInterfaceName() : nil,
            wifi: includeWiFi ? WiFi.current() : nil, timestamp: .now)
    }

    /// The cached ports, re-read first when `refresh` is set or an interface is new.
    ///
    /// Names are compared with the interfaces present at the last refresh rather than with
    /// the ports, because virtual interfaces (utun, awdl, lo0) never have a port.
    private func ports(for interfaces: [InterfaceRecord], refresh: Bool) -> [HardwarePort] {
        let names = Set(interfaces.map(\.name))
        if !refresh, let cached = cache.withLock({ $0 }), names.isSubset(of: cached.knownNames) {
            return cached.ports
        }
        let fresh = PortCache(ports: HardwarePorts.all(), knownNames: names)
        if fresh.ports.isEmpty {
            Self.logger.error("SystemConfiguration listed no network ports; no traffic will be counted")
        }
        cache.withLock { $0 = fresh }
        return fresh.ports
    }
}
