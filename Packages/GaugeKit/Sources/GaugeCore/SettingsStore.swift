import Foundation

/// A Bluetooth device remembered by ``SettingsStore/knownDevices``.
public struct KnownDevice: Codable, Sendable, Equatable {
    /// The device's name, as macOS showed it when last seen.
    public let name: String
    /// Its kind, as the Battery feature names it (`mouse`, `headphones`…).
    public let kind: String

    /// Creates a remembered device.
    public init(name: String, kind: String) {
        self.name = name
        self.kind = kind
    }
}

/// Typed, `UserDefaults`-backed user settings.
@MainActor
public final class SettingsStore {
    private static let allowedIntervalSeconds: Set<Int> = [1, 2, 5]
    private static let defaultIntervalSeconds = 2
    private static let intervalKey = "sampling.intervalSeconds"
    private nonisolated static let temperatureUnitKey = "display.temperatureUnit"

    private static let keepsHistoryKey = "history.enabled"
    private static let hasSeenWelcomeKey = "hasSeenWelcome"
    private static let menuBarOrderKey = "menuBar.order"
    private static let knownDevicesKey = "devices.known"

    private let defaults: UserDefaults
    /// The last decoded ``knownDevices`` and the data they came from, so reading them on
    /// every sampler tick doesn't decode JSON each time.
    private var decodedKnownDevices: (data: Data, devices: [String: KnownDevice])?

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

    /// Whether the value is shown beside a graph, ring or bar for `itemID`. Defaults to false.
    public func showValue(itemID: String) -> Bool {
        defaults.bool(forKey: Self.showValueKey(itemID))
    }

    /// Persists whether the value is shown beside the graphic for `itemID`.
    public func setShowValue(_ isOn: Bool, itemID: String) {
        defaults.set(isOn, forKey: Self.showValueKey(itemID))
    }

    /// Whether the warning is enabled for `itemID`, or `default` if never set.
    public func warningEnabled(itemID: String, default fallback: Bool) -> Bool {
        let key = Self.warningEnabledKey(itemID)
        guard defaults.object(forKey: key) != nil else { return fallback }
        return defaults.bool(forKey: key)
    }

    /// Persists whether the warning is enabled for `itemID`.
    public func setWarningEnabled(_ isOn: Bool, itemID: String) {
        defaults.set(isOn, forKey: Self.warningEnabledKey(itemID))
    }

    /// The warning threshold for `itemID`: the rule's default if never set or not a
    /// finite number, otherwise the stored value clamped into the rule's range.
    public func warningThreshold(itemID: String, rule: WarningRule) -> Double {
        let key = Self.warningThresholdKey(itemID)
        guard let stored = defaults.object(forKey: key) as? Double, stored.isFinite else {
            return rule.defaultThreshold
        }
        return min(max(stored, rule.range.lowerBound), rule.range.upperBound)
    }

    /// Persists the warning threshold for `itemID`.
    public func setWarningThreshold(_ threshold: Double, itemID: String) {
        defaults.set(threshold, forKey: Self.warningThresholdKey(itemID))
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

    /// The menu bar items' ids, left to right, as arranged in Settings. Empty until the
    /// user moves an item, or when the stored value isn't a list of strings; see
    /// ``MenuBarOrder`` for how it applies.
    public var menuBarOrder: [String] {
        get { defaults.stringArray(forKey: Self.menuBarOrderKey) ?? [] }
        set { defaults.set(newValue, forKey: Self.menuBarOrderKey) }
    }

    /// Bluetooth devices seen with a battery, by address, so one that is chosen but not
    /// connected can still be named. Empty when unset or unreadable.
    public var knownDevices: [String: KnownDevice] {
        get {
            guard let data = defaults.data(forKey: Self.knownDevicesKey) else { return [:] }
            // Compared by content, so a write through another store or `defaults` still shows.
            if let decoded = decodedKnownDevices, decoded.data == data { return decoded.devices }
            let devices = (try? JSONDecoder().decode([String: KnownDevice].self, from: data)) ?? [:]
            decodedKnownDevices = (data, devices)
            return devices
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: Self.knownDevicesKey)
        }
    }

    /// Whether long-term history is recorded. Defaults to true.
    public var keepsHistory: Bool {
        get {
            guard defaults.object(forKey: Self.keepsHistoryKey) != nil else { return true }
            return defaults.bool(forKey: Self.keepsHistoryKey)
        }
        set { defaults.set(newValue, forKey: Self.keepsHistoryKey) }
    }

    /// Whether the user has finished the Welcome window. Defaults to false.
    public var hasSeenWelcome: Bool {
        get { defaults.bool(forKey: Self.hasSeenWelcomeKey) }
        set { defaults.set(newValue, forKey: Self.hasSeenWelcomeKey) }
    }

    /// Display unit for temperatures. Defaults to Celsius, including when the
    /// stored value is unrecognised.
    public var temperatureUnit: TemperatureUnit {
        get { Self.currentTemperatureUnit(in: defaults) }
        set { defaults.set(newValue.rawValue, forKey: Self.temperatureUnitKey) }
    }

    /// The stored temperature unit, readable from any thread (menu bar threshold formatters
    /// are `@Sendable`). Reads the same key as ``temperatureUnit``, with the same fallback.
    public nonisolated static func currentTemperatureUnit(in defaults: UserDefaults = .standard)
        -> TemperatureUnit
    {
        defaults.string(forKey: temperatureUnitKey).flatMap(TemperatureUnit.init(rawValue:)) ?? .celsius
    }

    private static func styleKey(_ itemID: String) -> String { "item.\(itemID).style" }

    private static func enabledKey(_ itemID: String) -> String { "item.\(itemID).enabled" }

    private static func showValueKey(_ itemID: String) -> String { "item.\(itemID).showValue" }

    private static func warningEnabledKey(_ itemID: String) -> String {
        "item.\(itemID).warning.enabled"
    }

    private static func warningThresholdKey(_ itemID: String) -> String {
        "item.\(itemID).warning.threshold"
    }
}
