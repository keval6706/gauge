import CoreLocation
import GaugeCore
import Observation

/// Location permission, which macOS requires before CoreWLAN reveals the Wi-Fi network name.
///
/// Gauge asks only when the user turns on "Show Wi-Fi network name", and never reads a location.
@MainActor
protocol LocationAccess: AnyObject {
    /// Whether the app may read the Wi-Fi network name.
    var isAuthorized: Bool { get }
    /// Whether the user turned Location off for Gauge, or it is restricted, so the prompt
    /// won't show again and only System Settings can allow it. Observable in views.
    var isDenied: Bool { get }
    /// Shows the system's Location prompt.
    func requestAccess()
}

/// ``LocationAccess`` through `CLLocationManager`.
///
/// The manager is created lazily, on first use, so a user who never turns on the Wi-Fi
/// name never causes a `CLLocationManager` to exist.
@MainActor
@Observable
final class SystemLocationAccess: NSObject, LocationAccess, CLLocationManagerDelegate {
    private nonisolated static let logger = Log.logger(category: "network")
    @ObservationIgnored private var manager: CLLocationManager?
    /// The status from the latest delegate callback, so views update when it changes.
    private var reportedStatus: CLAuthorizationStatus?

    var isAuthorized: Bool {
        let status = authorizationStatus
        return status == .authorizedAlways || status == .authorized
    }

    var isDenied: Bool {
        let status = authorizationStatus
        return status == .denied || status == .restricted
    }

    func requestAccess() {
        locationManager().requestWhenInUseAuthorization()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Self.logger.info("Location authorization is now \(status.rawValue, privacy: .public)")
        Task { @MainActor [weak self] in self?.reportedStatus = status }
    }

    private var authorizationStatus: CLAuthorizationStatus {
        let manager = locationManager()
        return reportedStatus ?? manager.authorizationStatus
    }

    private func locationManager() -> CLLocationManager {
        if let manager { return manager }
        let created = CLLocationManager()
        created.delegate = self
        manager = created
        return created
    }
}
