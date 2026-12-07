import Foundation

/// Typed, `UserDefaults`-backed user settings.
@MainActor
public final class SettingsStore {
    private static let allowedIntervalSeconds: Set<Int> = [1, 2, 5]
    private static let defaultIntervalSeconds = 2
    private static let intervalKey = "sampling.intervalSeconds"
    private static let temperatureUnitKey = "display.temperatureUnit"

    private let defaults: UserDefaults

    /// Creates a store reading and writing `defaults`.
    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Whether the item with `itemID` is enabled, or `default` if never set.
    public func isEnabled(itemID: String, default fallback: Bool) -> Bool {
        let key = Self.enabledKey(itemID)
        guard defaults.object(forKey: key) != nil else { return fallback }
        return defaults.bool(forKey: key)
    }

    /// Persists whether the item with `itemID` is enabled.
    public func setEnabled(_ isOn: Bool, itemID: String) {
        defaults.set(isOn, forKey: Self.enabledKey(itemID))
    }

    /// The display style chosen for `itemID`, or `default` if never set or unrecognised.
    public func style(itemID: String, default fallback: MenuBarStyle) -> MenuBarStyle {
        defaults.string(forKey: Self.styleKey(itemID)).flatMap(MenuBarStyle.init(rawValue:))
            ?? fallback
    }

    /// Persists the display style for `itemID`.
    public func setStyle(_ style: MenuBarStyle, itemID: String) {
        defaults.set(style.rawValue, forKey: Self.styleKey(itemID))
    }

    /// Sampling interval. Only 1, 2 and 5 seconds are valid; a missing or any
    /// other stored value reads as 2 seconds. Assigning an invalid value is
    /// ignored: nothing is stored and the current value is kept.
    public var interval: Duration {
        get {
            let stored = defaults.integer(forKey: Self.intervalKey)
            let seconds =
                Self.allowedIntervalSeconds.contains(stored) ? stored : Self.defaultIntervalSeconds
            return .seconds(seconds)
        }
        set {
            let seconds = Int(newValue.components.seconds)
            guard newValue == .seconds(seconds), Self.allowedIntervalSeconds.contains(seconds)
            else { return }
            defaults.set(seconds, forKey: Self.intervalKey)
        }
    }

    /// Display unit for temperatures. Defaults to Celsius, including when the
    /// stored value is unrecognised.
    public var temperatureUnit: TemperatureUnit {
        get {
            defaults.string(forKey: Self.temperatureUnitKey).flatMap(TemperatureUnit.init(rawValue:))
                ?? .celsius
        }
        set { defaults.set(newValue.rawValue, forKey: Self.temperatureUnitKey) }
    }

    private static func styleKey(_ itemID: String) -> String { "item.\(itemID).style" }

    private static func enabledKey(_ itemID: String) -> String { "item.\(itemID).enabled" }
}
