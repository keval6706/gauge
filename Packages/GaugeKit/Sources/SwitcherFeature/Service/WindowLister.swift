import ApplicationServices
import CoreGraphics
import Foundation

/// Everything the switcher knows about open windows at one moment.
struct WindowSnapshot: Sendable {
    /// Every window and windowless app that may be listed, in no particular order.
    let entries: [SwitcherWindow]
    /// Window ids showing on screen, front to back.
    let frontToBack: [CGWindowID]
    /// Every window the window server knows, listed or not.
    let existing: Set<CGWindowID>

    static let empty = WindowSnapshot(entries: [], frontToBack: [], existing: [])
}

/// A running app as the lister sees it, read on the main thread.
struct ListedApp: Sendable {
    let app: SwitcherApp
    /// The app is an ordinary app with a Dock icon.
    let isRegular: Bool
    let bundlePath: String?
}

/// Gathers the windows a person can switch to. Runs off the main thread: it asks every app
/// through Accessibility, which can take a moment.
enum WindowLister {
    /// One row of the window server's window list.
    struct Row: Sendable {
        let id: CGWindowID
        let pid: pid_t
        let layer: Int
        let alpha: Double
        let bounds: CGRect
        let name: String
        let isOnScreen: Bool
    }

    /// Lists windows. `apps`: the running apps; `ownWindows`: this app's own windows, by id,
    /// with their titles (they can't be asked through Accessibility from here); `screens`:
    /// the screens' frames.
    static func list(
        apps: [ListedApp], ownPID: pid_t, ownWindows: [CGWindowID: String], screens: [CGRect]
    ) -> WindowSnapshot {
        let rows = windowRows()
        let regular = apps.filter(\.isRegular)
        let hosts = hostMap(rows: rows, apps: apps)
        let readings = readAccessibility(pids: Set(regular.map(\.app.pid)).subtracting([ownPID]))
        let topology = SpaceTopology(managedDisplaySpaces: WindowServer.managedDisplaySpaces())
        // Gauge's own Settings window is listed too, though Gauge has no Dock icon.
        let listable = regular + apps.filter { $0.app.pid == ownPID && !$0.isRegular }
        let context = Context(
            apps: Dictionary(listable.map { ($0.app.pid, $0.app) }, uniquingKeysWith: { first, _ in first }),
            hosts: hosts, readings: readings, topology: topology, screens: screens, ownPID: ownPID,
            ownWindows: ownWindows)
        var entries = rows.compactMap { context.entry(for: $0) }
        let listed = Set(rows.map(\.id))
        entries += context.accessibilityOnlyEntries(excluding: listed)
        let withWindows = Set(entries.map(\.pid))
        for app in regular where app.app.pid != ownPID && !withWindows.contains(app.app.pid) && !app.app.name.isEmpty {
            // Only an app that answered and has no window gets an entry of its own.
            if readings[app.app.pid] != nil { entries.append(.app(app.app)) }
        }
        let frontToBack = rows.filter { $0.isOnScreen && $0.layer == 0 }.map(\.id)
        return WindowSnapshot(entries: entries, frontToBack: frontToBack, existing: listed)
    }

    /// The window server's list of every window, front to back.
    static func windowRows() -> [Row] {
        guard let info = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        return info.compactMap { row in
            guard let id = (row[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                let pid = (row[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
            else { return nil }
            var bounds = CGRect.zero
            if let dictionary = row[kCGWindowBounds as String] as? NSDictionary {
                bounds = CGRect(dictionaryRepresentation: dictionary) ?? .zero
            }
            return Row(
                id: id, pid: pid, layer: (row[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0,
                alpha: (row[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1, bounds: bounds,
                name: row[kCGWindowName as String] as? String ?? "",
                isOnScreen: (row[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false)
        }
    }

    /// Maps helper processes to the app whose bundle they live in, so a browser's helper
    /// windows list under the browser.
    private static func hostMap(rows: [Row], apps: [ListedApp]) -> [pid_t: pid_t] {
        let regular = apps.filter { $0.isRegular && $0.bundlePath != nil }
        let regularPIDs = Set(regular.map(\.app.pid))
        let paths = Dictionary(apps.compactMap { app in app.bundlePath.map { (app.app.pid, $0) } }) { first, _ in first
        }
        var hosts: [pid_t: pid_t] = [:]
        for pid in Set(rows.map(\.pid)) where !regularPIDs.contains(pid) {
            guard let path = paths[pid] else { continue }
            let host = regular.filter { path.hasPrefix(($0.bundlePath ?? "") + "/") }
                .max { ($0.bundlePath ?? "").count < ($1.bundlePath ?? "").count }
            if let host { hosts[pid] = host.app.pid }
        }
        return hosts
    }

    /// Each app's windows through Accessibility, asked side by side.
    private static func readAccessibility(pids: Set<pid_t>) -> [pid_t: [CGWindowID: AXWindowReading]] {
        guard AXIsProcessTrusted() else { return [:] }
        let list = Array(pids)
        let results = Results(count: list.count)
        DispatchQueue.concurrentPerform(iterations: list.count) { index in
            results.set(index, AXWindows.windows(of: list[index]))
        }
        var readings: [pid_t: [CGWindowID: AXWindowReading]] = [:]
        for (index, pid) in list.enumerated() {
            guard let windows = results.value(index) else { continue }
            readings[pid] = Dictionary(windows.map { ($0.windowID, $0.reading) }) { first, _ in first }
        }
        return readings
    }

    /// Answers gathered from concurrent reads.
    private final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [[AXWindows.Window]?]

        init(count: Int) { values = Array(repeating: nil, count: count) }

        func set(_ index: Int, _ value: [AXWindows.Window]?) {
            lock.withLock { values[index] = value }
        }

        func value(_ index: Int) -> [AXWindows.Window]? {
            lock.withLock { values[index] }
        }
    }
}
