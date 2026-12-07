import AppKit
import GaugeCore
import GaugeFeatures
import GaugeUI
import HistoryKit
import OSLog

/// Owns the app's long-lived objects and starts sampling once launch finishes.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let settingsModel: SettingsModel
    /// State behind the Updates settings and About's "Check for Updates…".
    let updatesModel: UpdatesModel
    private let updater: SparkleUpdater
    private let sampler: Sampler
    private let statusBarController: StatusBarController
    private let settings: SettingsStore
    private let features: [any Feature]
    /// Records history in the background. Nil until its store has been opened off the main
    /// actor shortly after launch; set once and never replaced.
    private(set) var historyRecorder: HistoryRecorder?

    /// The longest quitting waits for the last history flush.
    static let terminationFlushTimeout = Duration.seconds(2)
    private nonisolated static let logger = Log.logger(category: "history")

    override init() {
        let settings = SettingsStore()
        let features = FeatureRegistry.makeAll()
        let sampler = Sampler(interval: settings.interval)
        let controller = StatusBarController(
            features: features, settings: settings, sampler: sampler)
        self.sampler = sampler
        self.settings = settings
        self.features = features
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
        startHistory()
        updater.start()
        observeSleepAndWake()
    }

    /// Opens the history store off the main actor, then creates and starts the recorder.
    /// Launch doesn't wait for the disk; until the store is open nothing is recorded.
    private func startHistory() {
        Task {
            let store = await Self.openHistoryStore()
            let recorder = HistoryRecorder(
                sources: features, store: store, isEnabled: settings.keepsHistory)
            historyRecorder = recorder
            settingsModel.attachHistoryRecorder(recorder)
            recorder.start(sampler: sampler)
        }
    }

    /// The store in Application Support, or nil (logged) if it can't be opened.
    private nonisolated static func openHistoryStore() async -> HistoryStore? {
        await Task.detached(priority: .utility) { () -> HistoryStore? in
            do {
                let applicationSupport = try FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let directory = HistoryLocation.directory(
                    applicationSupport: applicationSupport, bundleID: Bundle.main.bundleIdentifier)
                return try HistoryStore(directory: directory)
            } catch {
                logger.error("Couldn't open history; not recording: \(String(describing: error), privacy: .public)")
                return nil
            }
        }.value
    }

    private func observeSleepAndWake() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(
            self, selector: #selector(systemWillSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(
            self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func systemWillSleep(_ notification: Notification) {
        guard let historyRecorder else { return }
        Task { await historyRecorder.systemWillSleep() }
    }

    @objc private func systemDidWake(_ notification: Notification) {
        historyRecorder?.systemDidWake()
    }

    /// Writes buffered history before quitting, waiting at most `terminationFlushTimeout`.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let historyRecorder else { return .terminateNow }
        Task {
            if await !runWithTimeout(Self.terminationFlushTimeout, { await historyRecorder.flush() }) {
                Self.logger.error("History flush didn't finish in time; quitting anyway")
            }
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Opening Gauge again (Finder, Spotlight, the Dock) shows Settings, the app's only
    /// window, so the user can always get back in even with every menu bar item hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController.openSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        historyRecorder?.stop()
        sampler.stop()
    }
}
