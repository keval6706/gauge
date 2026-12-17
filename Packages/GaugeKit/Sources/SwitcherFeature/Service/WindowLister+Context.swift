import CoreGraphics
import Foundation

extension WindowLister {
    /// What one listing knows, and the rules that turn a window server row into an entry.
    struct Context {
        let apps: [pid_t: SwitcherApp]
        /// Helper process to the app it belongs to.
        let hosts: [pid_t: pid_t]
        /// Each answering app's windows, by id.
        let readings: [pid_t: [CGWindowID: AXWindowReading]]
        let topology: SpaceTopology?
        let screens: [CGRect]
        let ownPID: pid_t
        let ownWindows: [CGWindowID: String]

        /// The entry for a window server row, or nil when it isn't a window to switch to.
        func entry(for row: Row) -> SwitcherWindow? {
            guard row.layer == 0 else { return nil }
            if row.pid == ownPID { return ownEntry(row) }
            let pid = apps[row.pid] != nil ? row.pid : hosts[row.pid]
            guard let pid, let app = apps[pid] else { return nil }
            let reading = readings[row.pid]?[row.id] ?? readings[pid]?[row.id]
            let answered = readings[row.pid] != nil || readings[pid] != nil
            let spaces = WindowServer.spaces(of: row.id)
            let onHiddenSpace = topology?.isOnHiddenSpace(spaces ?? []) ?? false
            let normalLevel = row.layer == 0
            let fills = WindowRules.fills(row.bounds, screens: screens)
            if let reading {
                if WindowRules.verdict(reading, isNormalLevel: normalLevel, fillsScreen: fills) == .notWindow {
                    return nil
                }
            } else if !keepsUnread(row, spaces: spaces, onHiddenSpace: onHiddenSpace, app: app, answered: answered) {
                return nil
            }
            let minimized = reading?.isMinimized ?? false
            guard let frame = frame(row, reading: reading, minimized: minimized) else { return nil }
            if row.alpha <= 0 && !minimized && !app.isHidden { return nil }
            let fullscreen =
                (reading?.isFullscreen ?? false) || reading?.subrole == "AXFullScreenWindow"
                || (topology?.isOnFullscreenSpace(spaces ?? []) ?? false) || fills
            let title = row.name.isEmpty ? (reading?.title ?? "") : row.name
            let state = WindowState(
                ownerPID: row.pid, isMinimized: minimized, isFullscreen: fullscreen, isOnOtherSpace: onHiddenSpace)
            return .window(row.id, app: app, title: title, frame: frame, state: state)
        }

        /// A window the app didn't describe: kept when the window server shows it's a real
        /// window, dropped when it's a leftover surface or an invisible helper.
        private func keepsUnread(
            _ row: Row, spaces: [UInt64]?, onHiddenSpace: Bool, app: SwitcherApp, answered: Bool
        ) -> Bool {
            // A window on no Space at all, and not showing, is a leftover.
            if let spaces, spaces.isEmpty, !row.isOnScreen { return false }
            // The app answered and didn't list it: kept only when it's on another Space (apps
            // often list only this Space's windows) or hidden with its app. Anything else it
            // left out, such as a popup or tooltip, isn't a window.
            if answered { return onHiddenSpace || app.isHidden }
            // No answer (a busy app, or no Accessibility permission): the window server decides,
            // and an untitled surface that isn't showing anywhere is an invisible helper.
            return row.isOnScreen || onHiddenSpace || app.isHidden || !row.name.isEmpty
        }

        /// The window's frame, or nil when it's too small to be a window. A minimized window
        /// with no size gets a placeholder.
        private func frame(_ row: Row, reading: AXWindowReading?, minimized: Bool) -> CGRect? {
            if WindowRules.isLargeEnough(row.bounds.size) { return row.bounds }
            if let frame = reading?.frame, WindowRules.isLargeEnough(frame.size) { return frame }
            return minimized ? CGRect(origin: row.bounds.origin, size: WindowRules.minimumSize) : nil
        }

        /// This app's own windows: only the titled ones it shows.
        private func ownEntry(_ row: Row) -> SwitcherWindow? {
            guard let title = ownWindows[row.id], let app = apps[ownPID] else { return nil }
            return .window(row.id, app: app, title: title, frame: row.bounds, state: WindowState())
        }

        /// Windows apps described that the window server's list left out, typically fullscreen
        /// windows on other Spaces.
        func accessibilityOnlyEntries(excluding listed: Set<CGWindowID>) -> [SwitcherWindow] {
            var entries: [SwitcherWindow] = []
            for (pid, windows) in readings {
                guard let app = apps[pid] else { continue }
                for (id, reading) in windows where !listed.contains(id) {
                    let fills = reading.frame.map { WindowRules.fills($0, screens: screens) } ?? false
                    guard WindowRules.verdict(reading, isNormalLevel: true, fillsScreen: fills) == .window,
                        let frame = reading.frame, WindowRules.isLargeEnough(frame.size)
                    else { continue }
                    let state = WindowState(
                        isMinimized: reading.isMinimized, isFullscreen: reading.isFullscreen, isOnOtherSpace: true)
                    entries.append(.window(id, app: app, title: reading.title ?? "", frame: frame, state: state))
                }
            }
            return entries
        }
    }
}
