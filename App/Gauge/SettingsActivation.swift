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

/// Opens Settings from AppKit code (menus, the app delegate), which has no SwiftUI
/// environment and so no `openSettings` action of its own.
///
/// `request()` bumps a counter; `SettingsOpenerView`, hosted in the menu bar, observes
/// it and calls its environment's `openSettings`. Only first-party API is used.
@MainActor
@Observable
final class SettingsOpener {
    /// How many times Settings has been requested; the view reacts to each change.
    private(set) var requests = 0

    /// Asks the hosted `SettingsOpenerView` to open Settings.
    func request() {
        requests += 1
    }
}

/// An invisible view that owns `@Environment(\.openSettings)` on behalf of AppKit
/// callers. It must stay in a live window, so `StatusBarController` keeps it inside a
/// status item button.
struct SettingsOpenerView: View {
    let opener: SettingsOpener

    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onChange(of: opener.requests) {
                SettingsActivation.open(with: openSettings)
            }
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

    /// Gives the window an (empty) unified toolbar, as System Settings has. Without a
    /// toolbar the Settings scene gets a plain title bar: small corners, a small grey
    /// title and none of the macOS 26+ glass chrome.
    ///
    /// Both layouts draw the page title in the content, so the system title is hidden;
    /// `NSWindow.title` still follows the page for the Window menu and VoiceOver. On
    /// macOS 26 and later `GlassSettingsLayout` draws the whole window, so the content
    /// also extends under the title bar.
    private static func adoptSystemSettingsChrome(_ window: NSWindow) {
        if window.toolbar == nil {
            window.toolbar = NSToolbar(identifier: "io.github.gauge.settings")
            window.toolbarStyle = .unified
        }
        // Both layouts draw the page title in the content.
        window.titleVisibility = .hidden
        if #available(macOS 26, *) {
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObserving()
        guard let window else { return }
        Self.adoptSystemSettingsChrome(window)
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
