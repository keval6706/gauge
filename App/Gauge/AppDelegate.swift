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
    /// Records history in the background. It opens its store off the main actor, and only
    /// while history is on, so it may not be available yet (`isAvailable`).
    let historyRecorder: HistoryRecorder
    /// Waits up to 2 s for the last history flush when Gauge quits.
    private let terminationFlush = TerminationFlush(timeout: .seconds(2))

    private nonisolated static let logger = Log.logger(category: "history")

    override init() {
        let settings = SettingsStore()
        let features = FeatureRegistry.makeAll()
        let sampler = Sampler(interval: settings.interval)
        let historyRecorder = HistoryRecorder(
            sources: features, isEnabled: settings.keepsHistory,
            openStore: { await Self.openHistoryStore() },
            deleteFiles: { try await Self.deleteHistoryFiles() })
        let controller = StatusBarController(
            features: features, settings: settings, sampler: sampler, historyRecorder: historyRecorder)
        self.sampler = sampler
        self.statusBarController = controller
        self.historyRecorder = historyRecorder
        self.settingsModel = SettingsModel(
            features: features, settings: settings, sampler: sampler, controller: controller,
            historyRecorder: historyRecorder)
        let updater = SparkleUpdater()
        self.updater = updater
        self.updatesModel = UpdatesModel(
            updater: updater, isConfigured: UpdateConfiguration.isConfigured, appVersion: AboutPane.version)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBarController.reload()
        sampler.start()
        historyRecorder.start(sampler: sampler)
        updater.start()
        observeSleepAndWake()
    }

    /// True when Gauge runs as the host of its unit tests, which must not touch the user's
    /// Application Support.
    private nonisolated static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Opens the store in Application Support off the main actor, or returns nil (logged) if it
    /// can't be opened. Nil under unit tests, so they never create or change the user's history.
    private nonisolated static func openHistoryStore() async -> (any HistoryStoring)? {
        guard !isRunningTests else { return nil }
        return await Task.detached(priority: .utility) { () -> HistoryStore? in
            do {
                return try HistoryStore(directory: historyDirectory())
            } catch {
                logger.error("Couldn't open history; not recording: \(String(describing: error), privacy: .public)")
                return nil
            }
        }.value
    }

    /// Deletes history files left on disk when no store is open (history was off at launch, or
    /// the store couldn't be opened), off the main actor. Does nothing under unit tests.
    private nonisolated static func deleteHistoryFiles() async throws {
        guard !isRunningTests else { return }
        try await Task.detached(priority: .utility) {
            try HistoryStore.deleteFiles(in: historyDirectory())
        }.value
    }

    /// `~/Library/Application Support/<bundle id>`, created if needed.
    private nonisolated static func historyDirectory() throws -> URL {
        let applicationSupport = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return HistoryLocation.directory(
            applicationSupport: applicationSupport, bundleID: Bundle.main.bundleIdentifier)
    }

    private func observeSleepAndWake() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(
            self, selector: #selector(systemWillSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(
            self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func systemWillSleep(_ notification: Notification) {
        Task { await historyRecorder.systemWillSleep() }
    }

    @objc private func systemDidWake(_ notification: Notification) {
        historyRecorder.systemDidWake()
    }

    /// Writes buffered history before quitting, waiting at most 2 s.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        terminationFlush.begin(
            flush: { [historyRecorder] in await historyRecorder.flush() },
            reply: { NSApp.reply(toApplicationShouldTerminate: true) })
    }

    /// Opening Gauge again (Finder, Spotlight, the Dock) shows Settings, the app's only
    /// window, so the user can always get back in even with every menu bar item hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController.openSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        historyRecorder.stop()
        sampler.stop()
    }
}
