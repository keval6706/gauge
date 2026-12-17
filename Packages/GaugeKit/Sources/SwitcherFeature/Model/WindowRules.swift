import CoreGraphics
import Foundation

/// What Accessibility said about one window, for deciding whether it is a real window.
struct AXWindowReading: Hashable, Sendable {
    var role: String?
    var subrole: String?
    var title: String?
    var isMinimized = false
    var isFullscreen = false
    /// The window's minimize button can be pressed.
    var canMinimize = false
    var frame: CGRect?
    /// A read of its role or subrole timed out.
    var timedOut = false
}

/// A window showing on screen, as the window server lists it.
struct ScreenWindow: Equatable, Sendable {
    let layer: Int
    let alpha: Double
    let bounds: CGRect
}

/// The pure rules for which surfaces count as windows a person would switch to.
enum WindowRules {
    /// The smallest window listed, in points; smaller ones are helpers and slivers.
    static let minimumSize = CGSize(width: 80, height: 60)
    /// How close a window must be to a screen's size, in points, to fill it.
    static let fillTolerance: CGFloat = 2
    /// The most entries one switcher shows.
    static let maximumEntries = 48

    /// The verdict on one Accessibility window.
    enum Verdict: Equatable, Sendable {
        /// A window a person uses.
        case window
        /// A sheet, panel, popover or other surface that is not one.
        case notWindow
        /// Accessibility didn't answer in time; the window server decides.
        case unanswered
    }

    /// Whether `reading` is a window a person would switch to. `isNormalLevel`: the window
    /// server shows it at the level of ordinary windows. `fillsScreen`: it covers a whole screen.
    static func verdict(_ reading: AXWindowReading, isNormalLevel: Bool, fillsScreen: Bool) -> Verdict {
        let isWindowRole = reading.role == "AXWindow"
        if reading.isFullscreen || reading.subrole == "AXFullScreenWindow" { return .window }
        if reading.isMinimized && isWindowRole { return .window }
        if reading.timedOut { return .unanswered }
        switch reading.subrole {
        case "AXStandardWindow":
            return .window
        case "AXUnknown":
            // Games and audio apps draw their own window frame and report no subrole.
            return isWindowRole && (isNormalLevel || fillsScreen) ? .window : .notWindow
        case "AXDialog":
            // macOS calls a hidden app's windows dialogs; real dialogs can't be minimized.
            return isWindowRole && isNormalLevel && reading.canMinimize ? .window : .notWindow
        case "AXFloatingWindow":
            // A video player filling the screen; other floating panels are tools.
            return isWindowRole && fillsScreen ? .window : .notWindow
        case nil, "":
            return isWindowRole ? .window : .notWindow
        default:
            return .notWindow
        }
    }

    /// Whether `size` is big enough to be listed.
    static func isLargeEnough(_ size: CGSize) -> Bool {
        size.width >= minimumSize.width && size.height >= minimumSize.height
    }

    /// Whether `frame` fills one of `screens`.
    static func fills(_ frame: CGRect, screens: [CGRect]) -> Bool {
        screens.contains { screen in
            abs(frame.width - screen.width) <= fillTolerance && abs(frame.height - screen.height) <= fillTolerance
        }
    }

    /// Whether a game or other app in front owns a display: it shows a window above ordinary
    /// windows that covers a whole display. Then ⌘Tab is left to macOS, which the game expects.
    static func ownsDisplay(windows: [ScreenWindow], displays: [CGRect]) -> Bool {
        let statusBarLevel = 25
        let draggingLevel = 500
        return windows.contains { window in
            window.layer >= statusBarLevel && window.layer != draggingLevel && window.alpha > 0
                && displays.contains { window.bounds.contains($0) }
        }
    }
}
