import CoreGraphics
import Foundation

/// The order windows and apps were last used in, most recent first. Kept in memory only.
struct UseHistory: Equatable, Sendable {
    /// The most windows and apps remembered.
    static let limit = 256

    private(set) var windows: [CGWindowID] = []
    private(set) var apps: [pid_t] = []

    /// `window` of `pid` got focus.
    mutating func recordFocus(window: CGWindowID, pid: pid_t) {
        windows.removeAll { $0 == window }
        windows.insert(window, at: 0)
        if windows.count > Self.limit { windows.removeLast(windows.count - Self.limit) }
        recordApp(pid)
    }

    /// `pid` became the active app.
    mutating func recordApp(_ pid: pid_t) {
        apps.removeAll { $0 == pid }
        apps.insert(pid, at: 0)
        if apps.count > Self.limit { apps.removeLast(apps.count - Self.limit) }
    }

    /// The switcher switched from `source` to `target`: the target comes first and the source
    /// second, so a quick ⌘Tab goes straight back. Switching to an app with no window keeps
    /// the source window first among windows.
    mutating func recordSwitch(to target: SwitcherWindow, from source: SwitcherWindow?) {
        if let sourceWindow = source?.windowID, let sourcePID = source?.pid {
            recordFocus(window: sourceWindow, pid: sourcePID)
        }
        if let targetWindow = target.windowID {
            recordFocus(window: targetWindow, pid: target.pid)
        } else {
            recordApp(target.pid)
        }
    }

    /// `window` closed.
    mutating func remove(window: CGWindowID) {
        windows.removeAll { $0 == window }
    }

    /// `pid` quit.
    mutating func remove(app pid: pid_t) {
        apps.removeAll { $0 == pid }
    }

    /// Drops windows and apps that no longer exist, and adds ones never seen in the window
    /// server's front-to-back order, after those already known.
    mutating func reconcile(existingWindows: Set<CGWindowID>, frontToBack: [CGWindowID], runningApps: [pid_t]) {
        windows.removeAll { !existingWindows.contains($0) }
        for window in frontToBack where !windows.contains(window) && windows.count < Self.limit {
            windows.append(window)
        }
        let running = Set(runningApps)
        apps.removeAll { !running.contains($0) }
        for pid in runningApps where !apps.contains(pid) && apps.count < Self.limit { apps.append(pid) }
    }

    /// `entries` in order of use: windows used before, most recent first, then the rest by
    /// how recently their app was used and how far back they sit on screen.
    func ordered(_ entries: [SwitcherWindow], frontToBack: [CGWindowID]) -> [SwitcherWindow] {
        let windowRank = Dictionary(windows.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        let appRank = Dictionary(apps.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        let depth = Dictionary(frontToBack.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        return entries.enumerated().sorted { lhs, rhs in
            let left = key(lhs.element, index: lhs.offset, windowRank, appRank, depth)
            let right = key(rhs.element, index: rhs.offset, windowRank, appRank, depth)
            return left.lexicographicallyPrecedes(right)
        }.map(\.element)
    }

    private func key(
        _ entry: SwitcherWindow, index: Int, _ windowRank: [CGWindowID: Int], _ appRank: [pid_t: Int],
        _ depth: [CGWindowID: Int]
    ) -> [Int] {
        if let window = entry.windowID, let rank = windowRank[window] { return [0, rank, 0, index] }
        let app = appRank[entry.pid] ?? Int.max
        let place = entry.windowID.flatMap { depth[$0] } ?? Int.max
        return [1, app, place, index]
    }
}
