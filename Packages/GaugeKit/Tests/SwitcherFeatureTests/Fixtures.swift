import CoreGraphics
import Foundation

@testable import SwitcherFeature

/// Builds switcher entries for tests.
enum Fixtures {
    static func app(_ pid: pid_t, _ name: String = "App", bundleID: String? = nil, hidden: Bool = false)
        -> SwitcherApp
    {
        SwitcherApp(pid: pid, bundleID: bundleID ?? "test.\(name)", name: name, bundleURL: nil, isHidden: hidden)
    }

    static func window(
        _ id: CGWindowID, pid: pid_t, name: String = "App", title: String = "Window", minimized: Bool = false,
        fullscreen: Bool = false, otherSpace: Bool = false, hidden: Bool = false,
        frame: CGRect = CGRect(x: 0, y: 0, width: 800, height: 600)
    ) -> SwitcherWindow {
        .window(
            id, app: app(pid, name, hidden: hidden), title: title, frame: frame,
            state: WindowState(isMinimized: minimized, isFullscreen: fullscreen, isOnOtherSpace: otherSpace))
    }

    static func appEntry(_ pid: pid_t, _ name: String, bundleID: String? = nil) -> SwitcherWindow {
        .app(app(pid, name, bundleID: bundleID))
    }

    static func key(
        _ keyCode: UInt16, _ modifiers: SwitcherShortcut.Modifiers = .command, characters: String = "",
        isRepeat: Bool = false
    ) -> SwitcherKeyEvent {
        SwitcherKeyEvent(
            kind: .keyDown, keyCode: keyCode, modifiers: modifiers, isRepeat: isRepeat, characters: characters)
    }

    static let shortcuts = SwitcherShortcuts(apps: .appsDefault, windows: .windowsDefault, allWindows: nil)
}
