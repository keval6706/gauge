import GaugeCore
import GaugeUI

// MARK: - Running features

extension StatusBarController {
    /// Starts every running feature again from a fresh baseline, after a pause.
    func restartRunningFeatures() {
        for feature in features where startedFeatures.contains(type(of: feature).id) {
            feature.stop()
            feature.start(sampler: sampler)
        }
    }

    func setRunning(_ running: Bool, _ feature: any Feature) {
        let id = type(of: feature).id
        if running, !startedFeatures.contains(id) {
            feature.start(sampler: sampler)
            startedFeatures.insert(id)
        } else if !running, startedFeatures.contains(id) {
            feature.stop()
            startedFeatures.remove(id)
        }
    }
}
