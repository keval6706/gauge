import ApplicationServices
import CoreGraphics
import Foundation

/// Reads apps' windows through Accessibility, with short timeouts so a hung app can't stall
/// the switcher.
enum AXWindows {
    /// How long an app has to list its windows.
    static let appTimeout: Float = 0.1
    /// How long a window has to describe itself.
    static let windowTimeout: Float = 0.35

    /// One window as an app describes it.
    struct Window: Sendable {
        let windowID: CGWindowID
        let reading: AXWindowReading
    }

    /// The windows `pid` lists, its main and focused windows included; nil when the app didn't
    /// answer in time or Accessibility isn't allowed.
    static func windows(of pid: pid_t) -> [Window]? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, appTimeout)
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        guard result == .success || result == .noValue else { return nil }
        var elements = (value as? [AXUIElement]) ?? []
        for attribute in [kAXMainWindowAttribute, kAXFocusedWindowAttribute] {
            if let extra = element(app, attribute), !elements.contains(where: { CFEqual($0, extra) }) {
                elements.append(extra)
            }
        }
        var seen = Set<CGWindowID>()
        return elements.compactMap { element in
            guard let id = WindowServer.windowID(of: element), seen.insert(id).inserted else { return nil }
            return Window(windowID: id, reading: reading(of: element))
        }
    }

    /// The focused window of `pid`, or nil.
    static func focusedWindow(of pid: pid_t) -> CGWindowID? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, windowTimeout)
        return element(app, kAXFocusedWindowAttribute).flatMap(WindowServer.windowID(of:))
    }

    /// The window element of `pid` whose id is `windowID`, or nil.
    static func element(of pid: pid_t, windowID: CGWindowID) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, windowTimeout)
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        var candidates = (value as? [AXUIElement]) ?? []
        candidates += [kAXMainWindowAttribute, kAXFocusedWindowAttribute].compactMap { element(app, $0) }
        return candidates.first { WindowServer.windowID(of: $0) == windowID }
    }

    /// A window's role, subrole, title, state and frame, read in one round trip.
    static func reading(of element: AXUIElement) -> AXWindowReading {
        AXUIElementSetMessagingTimeout(element, windowTimeout)
        let names = [
            kAXRoleAttribute, kAXSubroleAttribute, "AXFullScreen", kAXMinimizedAttribute, kAXPositionAttribute,
            kAXSizeAttribute, kAXTitleAttribute,
        ]
        var values: CFArray?
        let result = AXUIElementCopyMultipleAttributeValues(
            element, names as CFArray, AXCopyMultipleAttributeOptions(rawValue: 0), &values)
        guard result == .success, let list = values as? [Any], list.count == names.count else {
            return AXWindowReading(timedOut: result == .cannotComplete)
        }
        var reading = AXWindowReading()
        reading.role = list[0] as? String
        reading.subrole = list[1] as? String
        reading.timedOut = isTimeout(list[0]) || isTimeout(list[1])
        reading.isFullscreen = (list[2] as? Bool) ?? false
        reading.isMinimized = (list[3] as? Bool) ?? false
        reading.title = list[6] as? String
        if let origin = point(list[4]), let size = size(list[5]) { reading.frame = CGRect(origin: origin, size: size) }
        if reading.subrole == "AXDialog" { reading.canMinimize = canMinimize(element) }
        return reading
    }

    /// Whether the window's minimize button can be pressed.
    private static func canMinimize(_ window: AXUIElement) -> Bool {
        guard let button = element(window, kAXMinimizeButtonAttribute) else { return false }
        AXUIElementSetMessagingTimeout(button, windowTimeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(button, kAXEnabledAttribute as CFString, &value) == .success else {
            return false
        }
        return (value as? Bool) ?? false
    }

    static func element(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, attribute as CFString, &value) == .success,
            let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)  // swiftlint:disable:this force_cast
    }

    private static func isTimeout(_ value: Any) -> Bool {
        let object = value as CFTypeRef
        guard CFGetTypeID(object) == AXValueGetTypeID() else { return false }
        let axValue = object as! AXValue  // swiftlint:disable:this force_cast
        guard AXValueGetType(axValue) == .axError else { return false }
        var error = AXError.success
        AXValueGetValue(axValue, .axError, &error)
        return error == .cannotComplete
    }

    private static func point(_ value: Any) -> CGPoint? {
        let object = value as CFTypeRef
        guard CFGetTypeID(object) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(object as! AXValue, .cgPoint, &point) ? point : nil  // swiftlint:disable:this force_cast
    }

    private static func size(_ value: Any) -> CGSize? {
        let object = value as CFTypeRef
        guard CFGetTypeID(object) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(object as! AXValue, .cgSize, &size) ? size : nil  // swiftlint:disable:this force_cast
    }
}
