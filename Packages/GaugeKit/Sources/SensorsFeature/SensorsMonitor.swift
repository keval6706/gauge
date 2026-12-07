import Foundation
import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// Temperatures and fan speeds: the Temperature item (the hottest CPU, GPU or SoC sensor)
/// and the Fans item (the fastest fan), which share one dropdown.
public final class SensorsMonitor: Feature {
    /// Stable identifier, `"sensors"`.
    public static let id: FeatureID = "sensors"
    /// User-visible name.
    public static let displayName = LocalizedStringResource("Sensors", bundle: .sensorsFeature)
    /// SF Symbol shown in Settings.
    public static let symbolName = "thermometer.medium"

    /// The temperatures the Temperature item's meters and graph span, in °C.
    static let temperatureRange: ClosedRange<Double> = 20...105
    /// Turns the Temperature item red at 95 °C by default; adjustable from 60 to 105 °C.
    static let temperatureWarningRule = WarningRule(
        comparison: .above, range: 60...105, step: 1, defaultThreshold: 95, defaultEnabled: true)
    /// Turns the Fans item red when the fastest fan passes a share of its range; off by default.
    static let fansWarningRule = WarningRule(
        comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: false)
    /// The widest fan speed the Fans item sizes its value slot for.
    static let widestRPM = 9999.0

    /// The feature's observable state.
    let model: SensorsModel
    /// The dropdown's options, shared by the detail and settings views.
    let preferences: SensorsPreferences
    private let reader: any SensorReading
    private let temperatureUnit: @Sendable () -> TemperatureUnit
    private var cachedInventory: SensorInventory?
    private var subscription: SamplerSubscription?
    /// How many of the dropdowns (Temperature's and Fans') are open; the full read runs
    /// while it is above 0.
    private var openDetailCount = 0

    /// Creates the feature. Pass a custom `reader` only in tests or previews.
    public convenience init(reader: any SensorReading = SystemSensorReader()) {
        self.init(reader: reader, preferences: SensorsPreferences())
    }

    /// Creates the feature with its options read from `preferences` and the display unit
    /// read from `temperatureUnit`, which is called again every time the items are built.
    init(
        reader: any SensorReading, preferences: SensorsPreferences,
        temperatureUnit: @escaping @Sendable () -> TemperatureUnit = { SettingsStore.currentTemperatureUnit() }
    ) {
        self.reader = reader
        self.model = SensorsModel(reader: reader)
        self.preferences = preferences
        self.temperatureUnit = temperatureUnit
    }

    /// What this Mac can report, asked of the reader once.
    private var inventory: SensorInventory {
        if let cachedInventory { return cachedInventory }
        let inventory = reader.inventory()
        cachedInventory = inventory
        return inventory
    }

    /// Available when the Mac has a temperature source or a fan.
    public var isAvailable: Bool { inventory.hasTemperatures || inventory.fanCount > 0 }

    /// The Temperature item, plus the Fans item on Macs with fans.
    ///
    /// Built afresh on every access with the current temperature unit, so the app's
    /// reload after a °C/°F change resizes the item for the new unit.
    public var menuBarItems: [MenuBarItem] {
        [temperatureItem(unit: temperatureUnit())] + (inventory.fanCount > 0 ? [fansItem] : [])
    }

    private func temperatureItem(unit: TemperatureUnit) -> MenuBarItem {
        MenuBarItem(
            id: "temperature", title: Self.resource("Temperature"), caption: Self.resource("Temp"),
            summary: Self.resource("The hottest CPU, GPU or SoC sensor."), symbolName: "thermometer.medium",
            tint: .orange, defaultEnabled: true,
            widestValueText: Formatters.temperature(celsius: Self.temperatureRange.upperBound, unit: unit),
            warningRule: Self.temperatureWarningRule,
            formatThreshold: { [temperatureUnit] in Formatters.temperature(celsius: $0, unit: temperatureUnit()) },
            reading: { [model, temperatureUnit] in Self.temperatureReading(model, unit: temperatureUnit()) })
    }

    private var fansItem: MenuBarItem {
        MenuBarItem(
            id: "fans", title: Self.resource("Fans"), caption: Self.resource("Fans"),
            summary: Self.resource("The speed of the fastest fan."), symbolName: "fan", tint: .cyan,
            defaultEnabled: false, widestValueText: SensorFormat.rpm(Self.widestRPM),
            warningRule: Self.fansWarningRule, formatThreshold: { Formatters.percent($0) },
            reading: { [model] in Self.fansReading(model) })
    }

    /// Where `celsius` sits in ``temperatureRange``, clamped to 0...1.
    static func temperatureFraction(celsius: Double) -> Double {
        let span = temperatureRange.upperBound - temperatureRange.lowerBound
        return min(max((celsius - temperatureRange.lowerBound) / span, 0), 1)
    }

    /// The Temperature item's reading: the hottest sensor in `unit`, with °C as the warning value.
    static func temperatureReading(_ model: SensorsModel, unit: TemperatureUnit) -> MenuBarReading {
        let celsius = model.displayedHottest?.celsius
        return MenuBarReading(
            valueText: celsius.map { Formatters.temperature(celsius: $0, unit: unit) },
            fraction: celsius.map(temperatureFraction), history: model.history.elements,
            historyRange: temperatureRange, warningValue: celsius)
    }

    /// The Fans item's reading: the fastest fan's speed, with its share of its range as
    /// the meter fraction and warning value.
    static func fansReading(_ model: SensorsModel) -> MenuBarReading {
        let fan = model.displayedFastestFan
        let fraction = fan.flatMap(fanFraction)
        let topRPM = model.fans.map(\.maximumRPM).filter { $0.isFinite && $0 > 0 }.max() ?? 1
        return MenuBarReading(
            valueText: fan.map { SensorFormat.rpm($0.rpm) }, fraction: fraction, history: model.fanHistory.elements,
            historyRange: 0...topRPM, warningValue: fraction)
    }

    /// The popover detail view. It reads the temperature unit on every render.
    public var detailView: AnyView {
        AnyView(SensorsDetailView(model: model, preferences: preferences, temperatureUnit: temperatureUnit))
    }

    /// The dropdown options: which temperature groups and whether the fans appear.
    public var settingsView: AnyView? { AnyView(SensorsSettingsView(preferences: preferences)) }

    /// Samples on every tick of `sampler`, starting right away. Calling it again replaces
    /// the previous subscription.
    public func start(sampler: Sampler) {
        subscription = sampler.subscribe { [weak model] in
            await model?.sample()
        }
        sampleNow()
    }

    /// Stops sampling.
    public func stop() {
        subscription?.cancel()
        subscription = nil
    }

    /// Reads every sensor while a dropdown is open, starting with a sample right away.
    /// Opens are counted, because the Temperature and Fans items each have one.
    public func detailDidOpen() {
        openDetailCount += 1
        model.includeAll = true
        sampleNow()
    }

    /// Goes back to reading only the sensors the menu bar needs once no dropdown is open.
    public func detailDidClose() {
        openDetailCount = max(openDetailCount - 1, 0)
        model.includeAll = openDetailCount > 0
    }

    /// Takes a sample now instead of waiting up to one interval for the next tick.
    private func sampleNow() {
        Task { [model] in await model.sample() }
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .sensorsFeature)
    }
}
