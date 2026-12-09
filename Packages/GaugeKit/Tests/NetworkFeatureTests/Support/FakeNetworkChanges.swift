import SystemKit
import os

@testable import NetworkFeature

/// A change watcher the test drives by hand: it reports changes only when told to.
final class FakeNetworkChangeWatcher: NetworkChangeWatching {
    private struct Handlers {
        var configuration: @Sendable () -> Void
        var reachability: @Sendable (Bool) -> Void
    }

    private let handlers = OSAllocatedUnfairLock<Handlers?>(uncheckedState: nil)
    private let counts = OSAllocatedUnfairLock(initialState: (starts: 0, stops: 0))

    var startCount: Int { counts.withLock { $0.starts } }
    var stopCount: Int { counts.withLock { $0.stops } }

    func start(
        onConfigurationChange: @escaping @Sendable () -> Void, onReachabilityChange: @escaping @Sendable (Bool) -> Void
    ) -> Bool {
        counts.withLock { $0.starts += 1 }
        let handlers = Handlers(configuration: onConfigurationChange, reachability: onReachabilityChange)
        self.handlers.withLockUnchecked { $0 = handlers }
        return true
    }

    func stop() {
        counts.withLock { $0.stops += 1 }
        handlers.withLockUnchecked { $0 = nil }
    }

    /// Reports a routing change, as the dynamic store would.
    func changeConfiguration() {
        handlers.withLockUnchecked { $0 }?.configuration()
    }

    /// Reports reachability, as the path monitor would.
    func changeReachability(_ online: Bool) {
        handlers.withLockUnchecked { $0 }?.reachability(online)
    }
}

/// A configuration reader that returns whatever the test last set.
final class FakeConfigurationReader: NetworkConfigurationReading {
    private let state = OSAllocatedUnfairLock(
        initialState: (configuration: NetworkConfiguration.empty, wifiName: String?.none, reads: 0))

    init(_ configuration: NetworkConfiguration = .empty, wifiName: String? = nil) {
        set(configuration, wifiName: wifiName)
    }

    var readCount: Int { state.withLock { $0.reads } }

    func set(_ configuration: NetworkConfiguration, wifiName: String? = nil) {
        state.withLock {
            $0.configuration = configuration
            $0.wifiName = wifiName
        }
    }

    func configuration() -> NetworkConfiguration {
        state.withLock {
            $0.reads += 1
            return $0.configuration
        }
    }

    func wifiName() -> String? { state.withLock { $0.wifiName } }
}

extension NetworkConfiguration {
    /// Wi-Fi on en0 at `ipv4` and `ipv6`, with a router and DNS server, plus an optional VPN.
    static func wifi(
        ipv4: String = "192.168.1.20", ipv6: [String] = ["2001:db8::20", "fe80::20%en0"], primary: String = "en0",
        vpn: String? = nil
    ) -> NetworkConfiguration {
        let wifi = ServiceAddressState(
            serviceID: "WIFI", interfaceName: "en0", ipv4: [ipv4], ipv6: ipv6, ipv4Router: "192.168.1.1",
            ipv6Router: "fe80::1")
        var services = [wifi]
        if let vpn {
            services.append(ServiceAddressState(serviceID: "VPN", interfaceName: vpn, ipv4: ["10.8.0.2"]))
        }
        return NetworkConfiguration(
            primaryInterface: primary, primaryService: "WIFI", ipv4Router: "192.168.1.1", ipv6Router: "fe80::1",
            dnsServers: ["192.168.1.1", "2001:db8::53"], services: services)
    }
}
