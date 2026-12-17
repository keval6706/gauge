import AppKit
import GaugeCore
import GaugeUI
import Observation
import SwiftUI

/// The App Switcher: holds its settings, runs while it's on, and opens on its shortcuts.
@MainActor
@Observable
public final class AppSwitcher {
    let preferences: SwitcherPreferences
    let previews = PreviewStore()
    /// The open session, or nil while the switcher is closed.
    var session: SessionState?
    /// Whether the panel is on screen (it waits for the appearance delay).
    var isPanelShown = false
    /// Settings is waiting for a shortcut to be pressed for this field.
    var recordingField: ShortcutField?
    /// The key watcher couldn't start: Accessibility permission is missing.
    private(set) var needsAccessibility = false
    /// Why the switcher is stepping aside right now, if it is.
    private(set) var pausedReason: PausedReason?

    /// A shortcut field of the settings.
    enum ShortcutField: Sendable { case apps, windows, allWindows }

    /// Why ⌘Tab is left to macOS for now.
    enum PausedReason: Sendable { case secureInput, game }

    @ObservationIgnored let inventory = WindowInventory()
    @ObservationIgnored let activator = WindowActivator()
    @ObservationIgnored let takeover = SystemSwitcherTakeover()
    @ObservationIgnored let conditions = SwitcherConditions()
    @ObservationIgnored var tap: KeyTap?
    @ObservationIgnored lazy var panel = SwitcherPanel(switcher: self)
    @ObservationIgnored var pendingShow: DispatchWorkItem?
    @ObservationIgnored var scrollAccumulated = 0.0
    @ObservationIgnored var lastScroll = Date.distantPast
    /// Where the pointer was when the panel opened; hover selects only once it moves away.
    @ObservationIgnored var hoverAnchor: CGPoint?
    @ObservationIgnored var gridColumns = 1
    @ObservationIgnored private var terminationObserver: NSObjectProtocol?
    /// Hands ⌘Tab back to macOS when Gauge is told to stop (`kill`, logging out), where the
    /// usual quit notification never comes.
    @ObservationIgnored private var stopSignal: DispatchSourceSignal?
    @ObservationIgnored private var isRunning = false

    /// The switcher with settings from user defaults.
    public init() {
        preferences = SwitcherPreferences()
        takeover.repairAfterCrash()
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.takeover.restore() }
        }
        signal(SIGTERM, SIG_IGN)
        let stopSignal = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        stopSignal.setEventHandler { [weak self] in
            // Stopping ends Gauge at once, as it did before this handler; only the keys are
            // handed back first.
            MainActor.assumeIsolated { self?.takeover.restore() }
            exit(0)
        }
        stopSignal.resume()
        self.stopSignal = stopSignal
        conditions.onChange = { [weak self] stepAside in self?.stepAside(stepAside) }
        inventory.onUpdate = { [weak self] in self?.inventoryUpdated() }
    }

    /// Whether the switcher is on.
    public var isEnabled: Bool {
        get { preferences.isEnabled }
        set {
            preferences.isEnabled = newValue
            apply()
        }
    }

    /// Starts or stops the switcher to match its settings, and passes changed shortcuts on.
    /// Call when the app has finished launching and after any setting changes.
    public func apply() {
        guard preferences.isEnabled else {
            stop()
            return
        }
        if !isRunning { start() }
        tap?.set(shortcuts: shortcuts)
        updateTakeover()
    }

    var shortcuts: SwitcherShortcuts {
        SwitcherShortcuts(
            apps: preferences.appsShortcut, windows: preferences.windowsShortcut,
            allWindows: preferences.usesAllWindowsShortcut ? preferences.allWindowsShortcut : nil)
    }

    private func start() {
        isRunning = true
        inventory.start()
        let tap = KeyTap(shortcuts: shortcuts) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        self.tap = tap
        needsAccessibility = !tap.start()
        conditions.start()
        _ = panel
    }

    private func stop() {
        guard isRunning else { return }
        isRunning = false
        cancelSession()
        tap?.stop()
        tap = nil
        conditions.stop()
        inventory.stop()
        previews.clear()
        takeover.restore()
        pausedReason = nil
    }

    /// Asks macOS for Accessibility permission again and retries the key watcher.
    func retryAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        guard isRunning, let tap else { return }
        needsAccessibility = !tap.start()
        if !needsAccessibility {
            inventory.stop()
            inventory.start()
            updateTakeover()
        }
    }

    private func updateTakeover() {
        let canTakeOver =
            isRunning && preferences.replacesSystemSwitcher && !needsAccessibility && pausedReason == nil
            && recordingField == nil
        if canTakeOver {
            let used = [shortcuts.apps, shortcuts.windows] + [shortcuts.allWindows].compactMap { $0 }
            takeover.suppress(matching: used)
        } else {
            takeover.restore()
        }
    }

    /// A password field or a game took the keyboard or display: macOS gets ⌘Tab back.
    private func stepAside(_ stepAside: Bool) {
        guard isRunning else { return }
        pausedReason =
            stepAside ? (conditions.isSecureInputOn ? .secureInput : .game) : nil
        if stepAside {
            cancelSession()
            tap?.stop()
        } else if let tap {
            needsAccessibility = !tap.start()
        }
        updateTakeover()
    }

    // MARK: - Recording shortcuts

    func startRecording(_ field: ShortcutField) {
        recordingField = field
        cancelSession()
        updateTakeover()
        tap?.set(mode: .recording)
    }

    func stopRecording() {
        recordingField = nil
        tap?.set(mode: .closed)
        updateTakeover()
    }

    func recorded(_ shortcut: SwitcherShortcut) {
        switch recordingField {
        case .apps: preferences.appsShortcut = shortcut
        case .windows: preferences.windowsShortcut = shortcut
        case .allWindows: preferences.allWindowsShortcut = shortcut
        case nil: break
        }
        recordingField = nil
        apply()
    }

    private func inventoryUpdated() {
        guard var session else {
            previews.prune(keeping: inventory.snapshot.existing)
            return
        }
        session.update(from: freshEntries(for: session))
        self.session = session
        if session.shown.isEmpty { cancelSession() }
    }
}

extension AppSwitcher: SettingsTool {
    /// The App Switcher's Settings page rows.
    public var settingsView: AnyView { AnyView(SwitcherSettingsView(switcher: self)) }
}
