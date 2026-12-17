import CoreGraphics
import Foundation

/// One entry of the switcher: a window, or an app that has no open window.
struct SwitcherWindow: Identifiable, Hashable, Sendable {
    /// What the entry stands for.
    enum Kind: Hashable, Sendable {
        /// A window, by its window server id.
        case window(CGWindowID)
        /// An app with no open window; choosing it opens the app.
        case app
    }

    let kind: Kind
    /// The app's process id.
    let pid: pid_t
    /// The process that owns the window: the app itself, or a helper inside its bundle.
    let ownerPID: pid_t
    let bundleID: String?
    let appName: String
    let bundleURL: URL?
    /// The window's title as the app gives it; empty when it has none.
    var title: String
    /// The window's frame in screen points, top-left origin; zero for an app entry.
    let frame: CGRect
    var isMinimized: Bool
    let isFullscreen: Bool
    /// The app is hidden (⌘H).
    let isAppHidden: Bool
    /// The window is on a Space that isn't showing.
    let isOnOtherSpace: Bool

    var id: String {
        switch kind {
        case .window(let windowID): "w:\(windowID)"
        case .app: "a:\(pid)"
        }
    }

    var windowID: CGWindowID? {
        if case .window(let windowID) = kind { windowID } else { nil }
    }

    var isApp: Bool { windowID == nil }

    /// What the card shows as its title: the window's title, else the app's name.
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? appName : trimmed
    }

    /// The app's name under the title, when the title doesn't already say it.
    var subtitle: String? {
        guard !isApp else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.caseInsensitiveCompare(appName) != .orderedSame else { return nil }
        return appName
    }

    /// A window entry.
    static func window(
        _ windowID: CGWindowID, app: SwitcherApp, title: String, frame: CGRect, state: WindowState
    ) -> SwitcherWindow {
        SwitcherWindow(
            kind: .window(windowID), pid: app.pid, ownerPID: state.ownerPID ?? app.pid, bundleID: app.bundleID,
            appName: app.name,
            bundleURL: app.bundleURL, title: title, frame: frame, isMinimized: state.isMinimized,
            isFullscreen: state.isFullscreen, isAppHidden: app.isHidden, isOnOtherSpace: state.isOnOtherSpace)
    }

    /// The entry of an app with no open window.
    static func app(_ app: SwitcherApp) -> SwitcherWindow {
        SwitcherWindow(
            kind: .app, pid: app.pid, ownerPID: app.pid, bundleID: app.bundleID, appName: app.name,
            bundleURL: app.bundleURL, title: "", frame: .zero, isMinimized: false, isFullscreen: false,
            isAppHidden: app.isHidden, isOnOtherSpace: false)
    }
}

/// A window's state flags, gathered while listing.
struct WindowState: Hashable, Sendable {
    /// The process that owns the window, when it's a helper rather than the app itself.
    var ownerPID: pid_t?
    var isMinimized = false
    var isFullscreen = false
    var isOnOtherSpace = false
}

/// A running app the switcher may list.
struct SwitcherApp: Hashable, Sendable {
    let pid: pid_t
    let bundleID: String?
    let name: String
    let bundleURL: URL?
    let isHidden: Bool
}
