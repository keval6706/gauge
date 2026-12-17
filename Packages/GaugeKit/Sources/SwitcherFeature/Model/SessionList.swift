import CoreGraphics
import Foundation

/// Which entries one opening of the switcher covers.
enum SessionScope: Equatable, Sendable {
    /// Every app and window (the Apps shortcut).
    case allApps
    /// The windows of the app in front (the Windows shortcut).
    case frontApp
    /// Every window of every app, without app entries (the All windows shortcut).
    case allWindows
}

/// The settings that shape a session's list, copied out of the preferences.
struct SessionOptions: Equatable, Sendable {
    var oneEntryPerApp = false
    var showsFullscreen = true
    var minimizedPlacement = SwitcherPreferences.MinimizedPlacement.normal
    var hiddenAppsLikeMinimized = true
    var windowlessApps = SwitcherPreferences.WindowlessApps.finder
    var currentDesktopOnly = false
    var appRules: [String: SwitcherPreferences.AppRule] = [:]
    /// When set, only windows mostly on this display are listed.
    var display: CGRect?
}

/// What one opening of the switcher asks for.
struct SessionRequest: Equatable, Sendable {
    let scope: SessionScope
    /// What the app in front is showing.
    let source: SessionSource
    /// Shift was held, so the last entry is selected.
    var backwards = false
}

/// What the app in front is showing when the shortcut is pressed.
struct SessionSource: Equatable, Sendable {
    let pid: pid_t?
    /// Its focused window, when known.
    let windowID: CGWindowID?
}

/// The entries of one session and which is selected first.
struct SessionList: Equatable, Sendable {
    let entries: [SwitcherWindow]
    let selection: Int
    /// The first entry is the window that was in front.
    var sourceIsFirst = false

    static let finderID = "com.apple.finder"

    /// Builds the list for a request from everything listed, in use order. The current window
    /// comes first and the one used before it second, which is selected, so a quick ⌘Tab goes
    /// back. Shift held selects the last entry instead.
    static func make(
        from all: [SwitcherWindow], request: SessionRequest, options: SessionOptions, history: UseHistory,
        frontToBack: [CGWindowID]
    ) -> SessionList {
        let scope = request.scope
        let source = request.source
        var entries = all.filter { included($0, scope: scope, options: options, source: source) }
        entries = history.ordered(entries, frontToBack: frontToBack)
        if options.minimizedPlacement == .end {
            let deferred = entries.filter { deferredToEnd($0, options: options) }
            entries = entries.filter { !deferredToEnd($0, options: options) } + deferred
        }
        if options.oneEntryPerApp && scope == .allApps { entries = grouped(entries, options: options) }
        entries = movingSourceFirst(entries, source: source)
        entries = capped(entries, keepsFinder: options.windowlessApps == .finder)
        let hasSource = entries.first.map { isSource($0, source) } ?? false
        return SessionList(
            entries: entries, selection: initialSelection(entries, request: request, hasSource: hasSource),
            sourceIsFirst: hasSource)
    }

    /// The entry selected first: the last one with Shift held, else the one after the current
    /// window, else the first of another app.
    private static func initialSelection(_ entries: [SwitcherWindow], request: SessionRequest, hasSource: Bool) -> Int {
        guard !entries.isEmpty else { return 0 }
        if request.backwards { return entries.count - 1 }
        if hasSource { return min(1, entries.count - 1) }
        return entries.firstIndex { $0.pid != request.source.pid } ?? 0
    }

    private static func included(
        _ entry: SwitcherWindow, scope: SessionScope, options: SessionOptions, source: SessionSource
    ) -> Bool {
        let rule = entry.bundleID.flatMap { options.appRules[$0] }
        if rule == .never || !inScope(entry, scope: scope, source: source) { return false }
        if entry.isApp { return listsWithoutWindow(entry, rule: rule, options: options, scope: scope) }
        if entry.isFullscreen && !options.showsFullscreen { return false }
        if options.minimizedPlacement == .hidden && deferredToEnd(entry, options: options) { return false }
        if options.currentDesktopOnly && entry.isOnOtherSpace && !entry.isFullscreen { return false }
        if let display = options.display, !isMostly(entry.frame, on: display) { return false }
        return true
    }

    private static func inScope(_ entry: SwitcherWindow, scope: SessionScope, source: SessionSource) -> Bool {
        switch scope {
        case .frontApp: entry.pid == source.pid
        case .allWindows: !entry.isApp
        case .allApps: true
        }
    }

    private static func listsWithoutWindow(
        _ entry: SwitcherWindow, rule: SwitcherPreferences.AppRule?, options: SessionOptions, scope: SessionScope
    ) -> Bool {
        // The Windows shortcut opens even for an app in front with no window.
        if scope == .frontApp { return true }
        guard options.display == nil else { return false }
        switch rule {
        case .showWithoutWindows: return true
        case .windowsOnly, .never: return false
        case nil: break
        }
        switch options.windowlessApps {
        case .none: return false
        case .finder: return entry.bundleID == finderID
        case .all: return true
        }
    }

    /// Minimized windows, and hidden apps' windows when they count as minimized.
    private static func deferredToEnd(_ entry: SwitcherWindow, options: SessionOptions) -> Bool {
        entry.isMinimized || (options.hiddenAppsLikeMinimized && entry.isAppHidden)
    }

    /// Whether most of `frame` is on `display`.
    static func isMostly(_ frame: CGRect, on display: CGRect) -> Bool {
        guard frame.width > 0, frame.height > 0 else { return true }
        let shared = frame.intersection(display)
        guard !shared.isNull else { return false }
        return shared.width * shared.height * 2 >= frame.width * frame.height
    }

    /// One entry per app: its most recent window, preferring one showing on screen, then a
    /// fullscreen one, over minimized or parked ones.
    private static func grouped(_ entries: [SwitcherWindow], options: SessionOptions) -> [SwitcherWindow] {
        var seen: [pid_t: Int] = [:]
        var result: [SwitcherWindow] = []
        for entry in entries {
            guard let index = seen[entry.pid] else {
                seen[entry.pid] = result.count
                result.append(entry)
                continue
            }
            if score(entry) > score(result[index]) { result[index] = entry }
        }
        return result
    }

    private static func score(_ entry: SwitcherWindow) -> Int {
        var score = 0
        if !entry.isMinimized && !entry.isOnOtherSpace && !entry.isApp { score += 2 }
        if entry.isFullscreen { score += 1 }
        return score
    }

    private static func isSource(_ entry: SwitcherWindow, _ source: SessionSource) -> Bool {
        if let window = source.windowID { return entry.windowID == window }
        return entry.pid == source.pid && !entry.isMinimized
    }

    /// The current window first: the focused one, else the app's first showing window, else
    /// its app entry.
    private static func movingSourceFirst(_ entries: [SwitcherWindow], source: SessionSource) -> [SwitcherWindow] {
        guard let pid = source.pid else { return entries }
        let index =
            source.windowID.flatMap { id in entries.firstIndex { $0.windowID == id } }
            ?? entries.firstIndex { $0.pid == pid && !$0.isApp && !$0.isMinimized && !$0.isOnOtherSpace }
            ?? entries.firstIndex { $0.pid == pid && $0.isApp }
        guard let index, index > 0 else { return entries }
        var moved = entries
        moved.insert(moved.remove(at: index), at: 0)
        return moved
    }

    /// At most 48 entries: the first two, then one per app in order, then the rest in order,
    /// so no app is crowded out by another's windows. The order is kept.
    static func capped(_ entries: [SwitcherWindow], keepsFinder: Bool = false) -> [SwitcherWindow] {
        let limit = WindowRules.maximumEntries
        guard entries.count > limit else { return entries }
        var kept = Set(entries.indices.prefix(2))
        var apps = Set(entries.prefix(2).map(\.pid))
        for (index, entry) in entries.enumerated() where kept.count < limit && !apps.contains(entry.pid) {
            kept.insert(index)
            apps.insert(entry.pid)
        }
        for index in entries.indices where kept.count < limit { kept.insert(index) }
        var result = entries.indices.filter(kept.contains).map { entries[$0] }
        if keepsFinder, let finder = entries.first(where: { $0.isApp && $0.bundleID == finderID }),
            !result.contains(finder)
        {
            result[result.count - 1] = finder
        }
        return result
    }
}
