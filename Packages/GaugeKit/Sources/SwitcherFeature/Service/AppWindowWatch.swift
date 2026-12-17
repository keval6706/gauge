import AppKit
import ApplicationServices

/// Watches every app's windows through Accessibility: opened, closed, renamed, minimized,
/// and which one has focus. Replaces reading the whole list on a timer.
@MainActor
final class AppWindowWatch {
    /// A window opened, closed, changed title or was minimized or restored.
    var onWindowsChanged: (() -> Void)?
    /// A window of an app got focus.
    var onFocusChanged: ((pid_t, CGWindowID) -> Void)?

    private var observers: [pid_t: AXObserver] = [:]

    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
    ]
    private static let windowNotifications = [
        kAXUIElementDestroyedNotification, kAXTitleChangedNotification, kAXWindowMiniaturizedNotification,
        kAXWindowDeminiaturizedNotification,
    ]

    /// Starts watching `apps` that have a Dock icon.
    func watch(_ apps: [NSRunningApplication]) {
        guard AXIsProcessTrusted() else { return }
        for app in apps where app.activationPolicy == .regular && observers[app.processIdentifier] == nil {
            let pid = app.processIdentifier
            guard pid != ProcessInfo.processInfo.processIdentifier else { continue }
            var observer: AXObserver?
            guard AXObserverCreate(pid, Self.callback, &observer) == .success, let observer else { continue }
            let element = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(element, AXWindows.appTimeout)
            let context = Unmanaged.passUnretained(self).toOpaque()
            for name in Self.appNotifications {
                AXObserverAddNotification(observer, element, name as CFString, context)
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            observers[pid] = observer
            watchWindows(of: element, observer: observer)
        }
    }

    /// Stops watching the app `pid`.
    func stop(_ pid: pid_t) {
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    func stopAll() {
        for pid in Array(observers.keys) { stop(pid) }
    }

    private func watchWindows(of app: AXUIElement, observer: AXObserver) {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        for window in (value as? [AXUIElement]) ?? [] { watch(window: window, observer: observer) }
    }

    private func watch(window: AXUIElement, observer: AXObserver) {
        AXUIElementSetMessagingTimeout(window, AXWindows.windowTimeout)
        let context = Unmanaged.passUnretained(self).toOpaque()
        for name in Self.windowNotifications {
            AXObserverAddNotification(observer, window, name as CFString, context)
        }
    }

    fileprivate func received(_ notification: String, element: AXUIElement, observer: AXObserver) {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        switch notification {
        case kAXWindowCreatedNotification:
            watch(window: element, observer: observer)
            onWindowsChanged?()
        case kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification:
            // The element named may be a window without focus; read the focused one.
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, AXWindows.windowTimeout)
            if let focused = AXWindows.element(app, kAXFocusedWindowAttribute),
                let id = WindowServer.windowID(of: focused)
            {
                onFocusChanged?(pid, id)
            }
        default:
            onWindowsChanged?()
        }
    }

    private static let callback: AXObserverCallback = { observer, element, notification, context in
        guard let context else { return }
        let watch = Unmanaged<AppWindowWatch>.fromOpaque(context).takeUnretainedValue()
        let name = notification as String
        // The observer's run loop source is on the main run loop, so this runs on main.
        let parts = Parts(element: element, observer: observer)
        MainActor.assumeIsolated { watch.received(name, element: parts.element, observer: parts.observer) }
    }

    /// Accessibility references handed from the callback to the main actor it already runs on.
    private struct Parts: @unchecked Sendable {
        let element: AXUIElement
        let observer: AXObserver
    }
}
