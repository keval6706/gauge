import CPUFeature
import GaugeUI

/// The list of features the app hosts, in menu bar order.
@MainActor
enum FeatureRegistry {
    /// Creates one instance of every feature. Add new features here.
    static func makeAll() -> [any Feature] {
        [CPUMonitor()]
    }
}
