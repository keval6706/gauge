import Foundation
import Observation

/// The App Switcher's settings, saved in user defaults.
@MainActor
@Observable
final class SwitcherPreferences {
    /// How the panel lays entries out.
    enum Layout: String, CaseIterable, Sendable {
        case previews, icons, simple
    }

    /// How big window previews are drawn.
    enum PreviewSize: String, CaseIterable, Sendable {
        case small, normal, large, extraLarge

        var scale: CGFloat {
            switch self {
            case .small: 0.75
            case .normal: 1
            case .large: 1.4
            case .extraLarge: 1.8
            }
        }
    }

    /// Where minimized windows go in the list.
    enum MinimizedPlacement: String, CaseIterable, Sendable {
        case normal, end, hidden
    }

    /// Which apps with no open window are listed.
    enum WindowlessApps: String, CaseIterable, Sendable {
        case none, finder, all
    }

    /// Which display the panel shows on.
    enum Placement: String, CaseIterable, Sendable {
        case pointer, menuBar, activeWindow
    }

    /// A rule for one app, which overrides the choices above.
    enum AppRule: String, CaseIterable, Sendable {
        case showWithoutWindows, windowsOnly, never
    }

    private let defaults: UserDefaults

    var isEnabled: Bool { didSet { save(isEnabled, Key.enabled) } }
    var layout: Layout { didSet { save(layout.rawValue, Key.layout) } }
    var appsShortcut: SwitcherShortcut { didSet { saveShortcut(appsShortcut, Key.appsShortcut) } }
    var windowsShortcut: SwitcherShortcut { didSet { saveShortcut(windowsShortcut, Key.windowsShortcut) } }
    var allWindowsShortcut: SwitcherShortcut {
        didSet { saveShortcut(allWindowsShortcut, Key.allWindowsShortcut) }
    }
    var usesAllWindowsShortcut: Bool { didSet { save(usesAllWindowsShortcut, Key.usesAllWindows) } }
    /// Turns off macOS's own ⌘Tab and ⌘` while the switcher runs, when its shortcuts use them.
    var replacesSystemSwitcher: Bool { didSet { save(replacesSystemSwitcher, Key.replaces) } }
    /// Milliseconds the shortcut is held before the panel shows.
    var appearanceDelay: Int { didSet { save(appearanceDelay, Key.delay) } }
    /// The most columns; 0 is Auto.
    var maximumColumns: Int { didSet { save(maximumColumns, Key.columns) } }
    var previewSize: PreviewSize { didSet { save(previewSize.rawValue, Key.previewSize) } }
    var oneEntryPerApp: Bool { didSet { save(oneEntryPerApp, Key.perApp) } }
    var instantSelection: Bool { didSet { save(instantSelection, Key.instant) } }
    var ignoresHover: Bool { didSet { save(ignoresHover, Key.ignoresHover) } }
    var showsHints: Bool { didSet { save(showsHints, Key.hints) } }
    var minimalPreviews: Bool { didSet { save(minimalPreviews, Key.minimal) } }
    var showsFullscreen: Bool { didSet { save(showsFullscreen, Key.fullscreen) } }
    var minimizedPlacement: MinimizedPlacement { didSet { save(minimizedPlacement.rawValue, Key.minimized) } }
    var hiddenAppsLikeMinimized: Bool { didSet { save(hiddenAppsLikeMinimized, Key.hiddenLikeMinimized) } }
    var windowlessApps: WindowlessApps { didSet { save(windowlessApps.rawValue, Key.windowless) } }
    var placement: Placement { didSet { save(placement.rawValue, Key.placement) } }
    var currentDisplayOnly: Bool { didSet { save(currentDisplayOnly, Key.displayOnly) } }
    var currentDesktopOnly: Bool { didSet { save(currentDesktopOnly, Key.desktopOnly) } }
    /// Rules by app, keyed by bundle id.
    var appRules: [String: AppRule] {
        didSet { defaults.set(appRules.mapValues(\.rawValue), forKey: Key.rules) }
    }
    /// Bundle ids of apps in front of which no previews are captured.
    var previewPausedApps: [String] { didSet { defaults.set(previewPausedApps, forKey: Key.paused) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Key.enabled) as? Bool ?? false
        layout = Self.value(defaults, Key.layout) ?? .previews
        appsShortcut = Self.shortcut(defaults, Key.appsShortcut) ?? .appsDefault
        windowsShortcut = Self.shortcut(defaults, Key.windowsShortcut) ?? .windowsDefault
        allWindowsShortcut = Self.shortcut(defaults, Key.allWindowsShortcut) ?? .allWindowsDefault
        usesAllWindowsShortcut = defaults.object(forKey: Key.usesAllWindows) as? Bool ?? false
        replacesSystemSwitcher = defaults.object(forKey: Key.replaces) as? Bool ?? true
        appearanceDelay = Self.clampedDelay(defaults.object(forKey: Key.delay) as? Int ?? 100)
        maximumColumns = Self.clampedColumns(defaults.object(forKey: Key.columns) as? Int ?? 0)
        previewSize = Self.value(defaults, Key.previewSize) ?? .normal
        oneEntryPerApp = defaults.bool(forKey: Key.perApp)
        instantSelection = defaults.bool(forKey: Key.instant)
        ignoresHover = defaults.bool(forKey: Key.ignoresHover)
        showsHints = defaults.object(forKey: Key.hints) as? Bool ?? true
        minimalPreviews = defaults.bool(forKey: Key.minimal)
        showsFullscreen = defaults.object(forKey: Key.fullscreen) as? Bool ?? true
        minimizedPlacement = Self.value(defaults, Key.minimized) ?? .normal
        hiddenAppsLikeMinimized = defaults.object(forKey: Key.hiddenLikeMinimized) as? Bool ?? true
        windowlessApps = Self.value(defaults, Key.windowless) ?? .finder
        placement = Self.value(defaults, Key.placement) ?? .pointer
        currentDisplayOnly = defaults.bool(forKey: Key.displayOnly)
        currentDesktopOnly = defaults.bool(forKey: Key.desktopOnly)
        appRules = Self.rules(defaults.dictionary(forKey: Key.rules))
        previewPausedApps = defaults.stringArray(forKey: Key.paused) ?? []
    }

    /// The windowless-apps choice in force: every app while macOS's ⌘Tab is replaced, so no
    /// running app becomes unreachable.
    var effectiveWindowlessApps: WindowlessApps {
        replacesSystemSwitcher && appsShortcut == .appsDefault ? .all : windowlessApps
    }

    /// Delays outside 0…500 ms are brought inside.
    static func clampedDelay(_ milliseconds: Int) -> Int { min(max(milliseconds, 0), 500) }

    /// Column limits are 0 (Auto) or 2…10.
    static func clampedColumns(_ columns: Int) -> Int { columns <= 0 ? 0 : min(max(columns, 2), 10) }

    /// The saved rules, with unknown values and blank ids dropped.
    static func rules(_ stored: [String: Any]?) -> [String: AppRule] {
        var rules: [String: AppRule] = [:]
        for (key, value) in stored ?? [:] {
            let id = key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, let raw = value as? String, let rule = AppRule(rawValue: raw) else { continue }
            rules[id] = rule
        }
        return rules
    }

    private static func value<T: RawRepresentable>(_ defaults: UserDefaults, _ key: String) -> T?
    where T.RawValue == String {
        defaults.string(forKey: key).flatMap { T(rawValue: $0) }
    }

    private static func shortcut(_ defaults: UserDefaults, _ key: String) -> SwitcherShortcut? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(SwitcherShortcut.self, from: $0) }
    }

    private func save(_ value: Bool, _ key: String) { defaults.set(value, forKey: key) }
    private func save(_ value: Int, _ key: String) { defaults.set(value, forKey: key) }
    private func save(_ value: String, _ key: String) { defaults.set(value, forKey: key) }

    private func saveShortcut(_ shortcut: SwitcherShortcut, _ key: String) {
        defaults.set(try? JSONEncoder().encode(shortcut), forKey: key)
    }

    private enum Key {
        static let enabled = "switcher.enabled"
        static let layout = "switcher.layout"
        static let appsShortcut = "switcher.shortcut.apps"
        static let windowsShortcut = "switcher.shortcut.windows"
        static let allWindowsShortcut = "switcher.shortcut.allWindows"
        static let usesAllWindows = "switcher.shortcut.allWindows.enabled"
        static let replaces = "switcher.replacesSystemSwitcher"
        static let delay = "switcher.appearanceDelay"
        static let columns = "switcher.maximumColumns"
        static let previewSize = "switcher.previewSize"
        static let perApp = "switcher.oneEntryPerApp"
        static let instant = "switcher.instantSelection"
        static let ignoresHover = "switcher.ignoresHover"
        static let hints = "switcher.showsHints"
        static let minimal = "switcher.minimalPreviews"
        static let fullscreen = "switcher.showsFullscreen"
        static let minimized = "switcher.minimizedPlacement"
        static let hiddenLikeMinimized = "switcher.hiddenAppsLikeMinimized"
        static let windowless = "switcher.windowlessApps"
        static let placement = "switcher.placement"
        static let displayOnly = "switcher.currentDisplayOnly"
        static let desktopOnly = "switcher.currentDesktopOnly"
        static let rules = "switcher.appRules"
        static let paused = "switcher.previewPausedApps"
    }
}
