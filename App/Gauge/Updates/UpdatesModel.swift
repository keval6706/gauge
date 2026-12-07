import Foundation
import Observation

/// The state behind Settings → General → Updates and About's "Check for Updates…".
///
/// It mirrors the updater into stored properties, refreshed whenever the updater reports
/// a change, so SwiftUI observes them. In a build that isn't configured for updates
/// (`UpdateConfiguration.isConfigured`), both controls are disabled and the status line
/// says why.
@MainActor
@Observable
final class UpdatesModel {
    /// Whether this build may check for updates at all.
    let isConfigured: Bool

    /// The automatic-check switch. Changing it records the user's consent with Sparkle,
    /// but only in a configured build.
    var automaticallyChecks: Bool {
        didSet {
            guard isConfigured, automaticallyChecks != updater.automaticallyChecksForUpdates else { return }
            updater.automaticallyChecksForUpdates = automaticallyChecks
        }
    }

    /// Whether "Check Now" is enabled: the build is configured and no check is running.
    private(set) var canCheckNow: Bool

    /// "Gauge 1.0 · last checked today at 09:12", or why updates are off.
    private(set) var statusLine: String

    @ObservationIgnored private let updater: any UpdaterControlling
    @ObservationIgnored private let appVersion: String
    @ObservationIgnored private let now: @MainActor () -> Date

    init(
        updater: any UpdaterControlling, isConfigured: Bool, appVersion: String,
        now: @escaping @MainActor () -> Date = Date.init
    ) {
        self.updater = updater
        self.isConfigured = isConfigured
        self.appVersion = appVersion
        self.now = now
        self.automaticallyChecks = updater.automaticallyChecksForUpdates
        self.canCheckNow = false
        self.statusLine = ""
        updater.onStateChange = { [weak self] in self?.refresh() }
        refresh()
    }

    /// Starts a manual check, which the spec allows before consent. Ignored while one is
    /// running or in a build that isn't configured.
    func checkNow() {
        guard canCheckNow else { return }
        updater.checkForUpdates()
    }

    /// Re-reads the updater's state.
    func refresh() {
        let checks = updater.automaticallyChecksForUpdates
        if automaticallyChecks != checks {
            automaticallyChecks = checks
        }
        canCheckNow = isConfigured && updater.canCheckForUpdates
        statusLine =
            isConfigured
            ? UpdateStatusFormatter.statusLine(
                version: appVersion, lastChecked: updater.lastUpdateCheckDate, now: now(),
                calendar: .current, locale: .current)
            : String(localized: "Updates aren't set up in this build.")
    }
}
