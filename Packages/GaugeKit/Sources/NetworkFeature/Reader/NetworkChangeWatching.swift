import SystemKit

/// Reports routing changes and internet reachability without polling.
///
/// The app uses SystemKit's ``NetworkChangeWatcher`` (dynamic store notifications and
/// `NWPathMonitor`); tests drive a fake.
protocol NetworkChangeWatching: Sendable {
    /// Starts watching; handlers may run on any thread. Returns whether routing changes
    /// will be reported.
    @discardableResult
    func start(
        onConfigurationChange: @escaping @Sendable () -> Void, onReachabilityChange: @escaping @Sendable (Bool) -> Void
    ) -> Bool
    /// Stops watching.
    func stop()
}

extension NetworkChangeWatcher: NetworkChangeWatching {}

/// Reads the routing state and the Wi-Fi network's name. May block; callers run it off the
/// main actor. Purely local.
protocol NetworkConfigurationReading: Sendable {
    /// The current routing state.
    func configuration() -> NetworkConfiguration
    /// The Wi-Fi network's name, or `nil` when not on one or not allowed to read it.
    func wifiName() -> String?
}

/// Reads the dynamic store and CoreWLAN through `SystemKit`.
struct SystemNetworkConfigurationReader: NetworkConfigurationReading {
    func configuration() -> NetworkConfiguration { DynamicStoreNetwork.current() }
    func wifiName() -> String? { WiFi.current()?.ssid }
}
