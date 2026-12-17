import AppKit
import ApplicationServices

/// Closes a window or quits an app from the switcher, as W, Q, a middle click or a card's
/// close button ask.
@MainActor
enum WindowCloser {
    /// How long after a close the list is read again, and how often after that.
    static let firstCheck: TimeInterval = 0.18
    static let laterChecks: TimeInterval = 0.35
    /// How long after Quit the app is checked.
    static let quitCheck: TimeInterval = 0.9

    /// Presses the window's close button. A fullscreen window, whose button is disabled,
    /// leaves fullscreen first. Calls `done` with whether the press went through.
    static func close(_ entry: SwitcherWindow, done: @escaping @MainActor (Bool) -> Void) {
        guard let windowID = entry.windowID else {
            done(false)
            return
        }
        if entry.pid == ProcessInfo.processInfo.processIdentifier {
            let window = NSApp.windows.first { CGWindowID($0.windowNumber) == windowID }
            window?.performClose(nil)
            done(window != nil)
            return
        }
        let owner = entry.ownerPID
        DispatchQueue.global(qos: .userInitiated).async {
            let pressed = pressClose(pid: owner, windowID: windowID, attempts: 6)
            DispatchQueue.main.async { MainActor.assumeIsolated { done(pressed) } }
        }
    }

    /// Quits the app; Finder is never quit. Calls `done` once it has quit or 0.9 s have passed,
    /// with whether it quit.
    static func quit(_ entry: SwitcherWindow, done: @escaping @MainActor (Bool) -> Void) {
        guard entry.bundleID != SessionList.finderID,
            let app = NSRunningApplication(processIdentifier: entry.pid), app.terminate()
        else {
            done(false)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + quitCheck) {
            done(app.isTerminated)
        }
    }

    /// Presses the close button, taking a fullscreen window out of fullscreen first and
    /// trying again while its button comes back. Runs off the main thread.
    private nonisolated static func pressClose(pid: pid_t, windowID: CGWindowID, attempts: Int) -> Bool {
        guard let window = AXWindows.element(of: pid, windowID: windowID),
            let button = AXWindows.element(window, kAXCloseButtonAttribute)
        else { return false }
        AXUIElementSetMessagingTimeout(button, AXWindows.windowTimeout)
        for attempt in 0..<attempts {
            var enabled: CFTypeRef?
            AXUIElementCopyAttributeValue(button, kAXEnabledAttribute as CFString, &enabled)
            if (enabled as? Bool) ?? true {
                let result = AXUIElementPerformAction(button, kAXPressAction as CFString)
                // A save dialog can hold the reply; the press still went through.
                return result == .success || result == .cannotComplete
            }
            if attempt == 0 {
                AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse)
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return false
    }
}
