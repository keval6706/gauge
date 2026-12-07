import AppKit
import GaugeCore
import GaugeFeatures
import GaugeUI

/// Owns the app's long-lived objects and starts sampling once launch finishes.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settingsModel: SettingsModel
    private let sampler: Sampler
    private let statusBarController: StatusBarController

    override init() {
        let settings = SettingsStore()
        let features = FeatureRegistry.makeAll()
        let sampler = Sampler(interval: settings.interval)
        let controller = StatusBarController(
            features: features, settings: settings, sampler: sampler)
        self.sampler = sampler
        self.statusBarController = controller
        self.settingsModel = SettingsModel(
            features: features, settings: settings, sampler: sampler, controller: controller)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBarController.reload()
        sampler.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        sampler.stop()
    }
}
