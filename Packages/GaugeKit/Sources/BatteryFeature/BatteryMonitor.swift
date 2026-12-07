import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// Charge, history, health and power of the internal battery.
///
/// Follows `CPUFeature`'s layout: `Reader/` turns IOKit readings into snapshots,
/// `Model/` holds observable state updated once per sampler tick, `Views/` render it.
public final class BatteryMonitor: Feature {
    /// Stable identifier, `"battery"`.
    public static let id: FeatureID = "battery"
    /// User-visible name.
    public static let displayName = LocalizedStringResource("Battery", bundle: .batteryFeature)
    /// SF Symbol shown in Settings, `"battery.100percent"`.
    public static let symbolName = "battery.100percent"

    /// The Battery pane of System Settings, which "Open Battery Settings…" opens.
    static let batterySettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")
        ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")

    private static let logger = Log.logger(category: "battery")

    /// The feature's observable state.
    let model: BatteryModel
    /// Whether this Mac has a battery, checked once: it is read on every render path.
    public let isAvailable: Bool
    private let settings: SettingsStore
    private var subscription: SamplerSubscription?

    /// Creates the feature. Pass a custom `reader` only in tests or previews.
    public convenience init(reader: any BatteryReading = SystemBatteryReader()) {
        self.init(reader: reader, settings: SettingsStore())
    }

    /// Creates the feature, reading the temperature unit from `settings`.
    init(reader: any BatteryReading, settings: SettingsStore) {
        self.model = BatteryModel(reader: reader)
        self.settings = settings
        self.isAvailable = reader.hasBattery()
    }

    /// A single "Battery" item showing the charge, on by default only on Macs with a battery.
    public var menuBarItems: [MenuBarItem] {
        let item = MenuBarItem(
            id: "battery", title: Self.displayName, caption: Self.displayName,
            summary: LocalizedStringResource("Battery charge.", bundle: .batteryFeature),
            symbolName: Self.symbolName, tint: .green, defaultEnabled: isAvailable,
            widestValueText: Formatters.percent(1),
            warningRule: WarningRule(
                comparison: .below, range: 0.05...0.5, step: 0.05, defaultThreshold: 0.2, defaultEnabled: true),
            formatThreshold: { Formatters.percent($0) },
            reading: { [model] in Self.menuBarReading(model) })
        return [item]
    }

    /// The menu bar reading for `model`: the charge and its history. The charge is the
    /// warning value only on battery power, so a low charge never turns red while plugged in.
    static func menuBarReading(_ model: BatteryModel) -> MenuBarReading {
        let snapshot = model.displayedSnapshot
        let charge = snapshot?.charge
        return MenuBarReading(
            valueText: charge.map { Formatters.percent($0) }, fraction: charge,
            history: model.history.elements, historyRange: 0...1,
            warningValue: snapshot?.isOnACPower == false ? charge : nil,
            symbolName: snapshot.map { menuBarSymbolName(charge: $0.charge, state: $0.state) })
    }

    /// The menu bar symbol for a battery at `charge` (0...1): the level rounded to the
    /// nearest quarter, as `battery.0percent` to `battery.100percent`, or
    /// `battery.100percent.bolt` while charging. Out-of-range charges are clamped.
    static func menuBarSymbolName(charge: Double, state: ChargingState) -> String {
        if state == .charging { return "battery.100percent.bolt" }
        let clamped = charge.isFinite ? min(max(charge, 0), 1) : (charge > 0 ? 1 : 0)
        let level = Int((clamped * 4).rounded(.toNearestOrAwayFromZero)) * 25
        return "battery.\(level)percent"
    }

    /// The popover detail view.
    public var detailView: AnyView {
        AnyView(BatteryDetailView(model: model, temperatureUnit: { [settings] in settings.temperatureUnit }))
    }

    /// No dropdown options.
    public var settingsView: AnyView? { nil }

    /// "Open Battery Settings…".
    public var menuItems: [DropdownMenuItem] {
        let openSettings = DropdownMenuItem(
            id: "batterySettings",
            title: LocalizedStringResource("Open Battery Settings…", bundle: .batteryFeature)
        ) {
            if !NSWorkspace.shared.open(Self.batterySettingsURL) {
                Self.logger.error("Couldn't open Battery Settings")
            }
        }
        return [openSettings]
    }

    /// Samples on every tick of `sampler`, and once right away.
    /// Calling it again replaces the previous subscription.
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

    /// Samples right away so the dropdown opens with fresh values.
    public func detailDidOpen() {
        sampleNow()
    }

    /// Nothing to do: the battery is sampled the same way whether or not the dropdown is open.
    public func detailDidClose() {}

    /// Takes a sample now instead of waiting up to one interval for the next tick.
    private func sampleNow() {
        Task { [model] in await model.sample() }
    }
}
