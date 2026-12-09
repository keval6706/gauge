import GaugeCore
import GaugeUI
import Observation
import SwiftUI

/// Pause Monitoring: stops the sampler, and with it history recording, and pauses the running
/// features' own background work (public IP lookups, watchers), until resumed.
///
/// Menu bar items keep their last values, dimmed, and dropdowns open on them without
/// sampling. The pause is not saved: Gauge always launches monitoring.
@MainActor
@Observable
final class MonitoringPause {
    /// Whether monitoring is paused.
    private(set) var isPaused = false

    /// Called on pause, after the sampler stops, so running features can pause their own work.
    @ObservationIgnored var onPause: (@MainActor () -> Void)?
    /// Called on resume, just before the sampler starts again, so running features can drop
    /// the baseline they kept from before the pause and resume their own work.
    @ObservationIgnored var onResume: (@MainActor () -> Void)?
    @ObservationIgnored private let sampler: Sampler

    init(sampler: Sampler) {
        self.sampler = sampler
    }

    /// Pauses when running, resumes when paused.
    func toggle() {
        setPaused(!isPaused)
    }

    /// Stops the sampler when `paused`; otherwise restarts it, sampling at once.
    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        if paused {
            sampler.stop()
            onPause?()
        } else {
            onResume?()
            sampler.start()
        }
    }
}

/// Tells `content` whether monitoring is paused (`\.isMonitoringPaused`), following
/// `pause` as it changes.
struct PauseEnvironment<Content: View>: View {
    let pause: MonitoringPause
    @ViewBuilder let content: Content

    var body: some View {
        content.environment(\.isMonitoringPaused, pause.isPaused)
    }
}
