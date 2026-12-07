import CoreLocation
import GaugeCore

/// Location permission, which macOS requires before CoreWLAN reveals the Wi-Fi network name.
///
/// Gauge asks only when the user turns on "Show Wi-Fi network name", and never reads a location.
@MainActor
protocol LocationAccess: AnyObject {
    /// Whether the app may read the Wi-Fi network name.
    var isAuthorized: Bool { get }
    /// Shows the system's Location prompt.
    func requestAccess()
}

/// ``LocationAccess`` through `CLLocationManager`.
///
/// The manager is created lazily, on first use, so a user who never turns on the Wi-Fi
/// name never causes a `CLLocationManager` to exist.
@MainActor
final class SystemLocationAccess: NSObject, LocationAccess, CLLocationManagerDelegate {
    private nonisolated static let logger = Log.logger(category: "network")
    private var manager: CLLocationManager?

    var isAuthorized: Bool {
        let status = locationManager().authorizationStatus
        return status == .authorizedAlways || status == .authorized
    }

    func requestAccess() {
        locationManager().requestWhenInUseAuthorization()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Self.logger.info("Location authorization is now \(status.rawValue, privacy: .public)")
    }

    private func locationManager() -> CLLocationManager {
        if let manager { return manager }
        let created = CLLocationManager()
        created.delegate = self
        manager = created
        return created
    }
}
