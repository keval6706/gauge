import SwiftUI

extension EnvironmentValues {
    /// Whether the user paused monitoring: values stop updating, so menu bar labels draw
    /// their last value dimmed and dropdown headers add "Paused" to their context line.
    /// The app sets it on every status item and dropdown; it is `false` by default.
    @Entry public var isMonitoringPaused = false
}
