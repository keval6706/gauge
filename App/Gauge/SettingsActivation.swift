import AppKit
import SwiftUI

/// Makes Settings, the app's only window, behave like a normal app window although
/// Gauge is a menu-bar-only (`LSUIElement`) app.
///
/// An accessory app is never frontmost by itself, so a newly opened Settings window can
/// land behind other apps and has no Dock icon or app switcher entry to get it back.
/// While Settings is open the app becomes a regular app (`.regular` activation policy)
/// and is activated; when the window closes, `SettingsWindowTracker` switches it back
/// to `.accessory`. Only first-party AppKit and SwiftUI API is used.
@MainActor
enum SettingsActivation {
    /// Opens Settings in front of other apps, using SwiftUI's `openSettings` action.
    static func open(with openSettings: OpenSettingsAction) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        openSettings()
    }
}

/// Placed in the Settings view hierarchy: brings its window to the front when it is
/// shown and returns the app to `.accessory` when it closes.
struct SettingsWindowTracker: NSViewRepresentable {
    func makeNSView(context: Context) -> SettingsWindowTrackerView { SettingsWindowTrackerView() }

    func updateNSView(_ nsView: SettingsWindowTrackerView, context: Context) {}
}

/// The AppKit side of `SettingsWindowTracker`.
final class SettingsWindowTrackerView: NSView {
    private var closeObserver: (any NSObjectProtocol)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObserving()
        guard let window else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { _ in
            MainActor.assumeIsolated { _ = NSApp.setActivationPolicy(.accessory) }
        }
    }

    isolated deinit {
        stopObserving()
    }

    private func stopObserving() {
        if let closeObserver {
            NotificationCenter.default.removeObserver(closeObserver)
        }
        closeObserver = nil
    }
}
