import AppKit
import GaugeCore
import GaugeFeatures
import GaugeUI

/// Owns the app's long-lived objects and starts sampling once launch finishes.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settingsModel: SettingsModel
    /// State behind the Updates settings and About's "Check for Updates…".
    let updatesModel: UpdatesModel
    private let updater: SparkleUpdater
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
        let updater = SparkleUpdater()
        self.updater = updater
        self.updatesModel = UpdatesModel(
            updater: updater, isConfigured: UpdateConfiguration.isConfigured, appVersion: AboutPane.version)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBarController.reload()
        sampler.start()
        updater.start()
    }

    /// Opening Gauge again (Finder, Spotlight, the Dock) shows Settings, the app's only
    /// window, so the user can always get back in even with every menu bar item hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController.openSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        sampler.stop()
    }
}
