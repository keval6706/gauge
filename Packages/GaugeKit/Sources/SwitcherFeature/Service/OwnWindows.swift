import AppKit

/// Gauge's own windows, as the window server knows them.
@MainActor
enum OwnWindows {
    /// The window server id of `window`, or nil when it has none: a window that has never been
    /// on screen has the number −1.
    static func id(of window: NSWindow) -> CGWindowID? {
        CGWindowID(exactly: window.windowNumber).flatMap { $0 > 0 ? $0 : nil }
    }
}
