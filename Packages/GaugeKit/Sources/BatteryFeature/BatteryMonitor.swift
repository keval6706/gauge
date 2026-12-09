import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// Charge, history, health and power of the internal battery, and the batteries of
/// Bluetooth devices the user chose to show.
///
/// Available on every Mac: one without a battery has no Mac battery item, only device
/// items, set up on the feature's own Settings page.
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
    /// Connected Bluetooth devices and which are chosen.
    let devices: DeviceBatteryModel
    /// Always true: a Mac without a battery still shows Bluetooth devices.
    public let isAvailable = true
    /// Whether this Mac has a battery, checked once: it is read on every render path.
    let hasBattery: Bool
    private let settings: SettingsStore
    private var subscription: SamplerSubscription?
    /// Whether the dropdown is open, which lists every connected device.
    private var isDetailOpen = false
    /// Lets history take each sample once.
    private var historyFreshness = HistoryFreshness()

    /// Creates the feature. Pass custom readers only in tests or previews.
    public convenience init(
        reader: any BatteryReading = SystemBatteryReader(),
        deviceReader: any DeviceBatteryReading = SystemDeviceBatteryReader()
    ) {
        self.init(reader: reader, deviceReader: deviceReader, settings: SettingsStore())
    }

    /// Creates the feature, reading the temperature unit and chosen devices from `settings`.
    init(reader: any BatteryReading, deviceReader: any DeviceBatteryReading, settings: SettingsStore) {
        self.model = BatteryModel(reader: reader)
        self.devices = DeviceBatteryModel(reader: deviceReader, settings: settings)
        self.settings = settings
        self.hasBattery = reader.hasBattery()
    }

    /// The "Battery" item showing the charge, on Macs with a battery, then one item per
    /// chosen Bluetooth device.
    public var menuBarItems: [MenuBarItem] {
        let deviceItems = DeviceMenuBarItems.items(model: devices, settings: settings)
        guard hasBattery else { return deviceItems }
        let item = MenuBarItem(
            id: "battery", title: Self.displayName, caption: Self.displayName,
            summary: LocalizedStringResource("Battery charge.", bundle: .batteryFeature),
            symbolName: Self.symbolName, tint: .green, defaultEnabled: true,
            warningRule: WarningRule(
                comparison: .below, range: 0.05...0.5, step: 0.05, defaultThreshold: 0.2, defaultEnabled: true),
            formatThreshold: { Formatters.percent($0) },
            reading: { [model] in Self.menuBarReading(model) })
        return [item] + deviceItems
    }

    /// Reports devices connecting, going away, or being chosen.
    public func observeMenuBarItems(_ onChange: @escaping @MainActor () -> Void) {
        devices.onChange = onChange
    }

    /// A page of its own only on a Mac without a battery, whose items have none.
    public var settingsPage: FeatureSettingsPage? {
        guard !hasBattery else { return nil }
        return FeatureSettingsPage(
            title: Self.displayName, symbolName: Self.symbolName, tint: .green,
            summary: LocalizedStringResource("Bluetooth device batteries.", bundle: .batteryFeature),
            content: AnyView(DevicesSettingsSection(devices: devices, settings: settings)))
    }

    /// "Batteries in the Menu Bar", below the Battery item's own settings.
    public func settingsSections(for itemID: String) -> AnyView? {
        guard itemID == "battery" else { return nil }
        return AnyView(DevicesSettingsSection(devices: devices, settings: settings, macBattery: model))
    }

    /// The menu bar reading for `model`: the charge, its history and the battery glyph. The
    /// charge is the warning value only on battery power, so a low charge never turns red
    /// while plugged in.
    static func menuBarReading(_ model: BatteryModel) -> MenuBarReading {
        let snapshot = model.displayedSnapshot
        let charge = snapshot?.charge
        let glyph = snapshot.map(menuBarGlyph)
        return MenuBarReading(
            valueText: charge.map { Formatters.percent($0) }, fraction: charge,
            history: model.history.elements, historyRange: 0...1,
            warningValue: snapshot?.isOnACPower == false ? charge : nil,
            symbolName: glyph?.levelSymbol, symbolOverlay: glyph?.menuBarOverlay,
            spokenStatus: glyph?.spokenStatus)
    }

    /// The glyph for `snapshot`, or for the `-battery.debugState` launch argument in DEBUG builds.
    private static func menuBarGlyph(_ snapshot: BatterySnapshot) -> BatteryGlyph {
        var power = (isOnACPower: snapshot.isOnACPower, isCharging: snapshot.state == .charging)
        #if DEBUG
            if let debugState = BatteryDebugState.current { power = debugState.power }
        #endif
        return BatteryGlyph.for(level: snapshot.charge, isOnACPower: power.isOnACPower, isCharging: power.isCharging)
    }

    /// The popover detail view.
    public var detailView: AnyView {
        AnyView(
            BatteryDetailView(
                model: model, devices: devices, temperatureUnit: { [settings] in settings.temperatureUnit }))
    }

    /// A device item opens its own dropdown; the Battery item opens ``detailView``.
    public func detailView(for itemID: String) -> AnyView {
        guard let id = Self.deviceID(itemID) else { return detailView }
        let name = settings.knownDevices[id]?.name ?? ""
        return AnyView(DeviceDetailView(devices: devices, id: id, name: name))
    }

    /// Devices have no history.
    public func historyCharts(for itemID: String) -> [HistoryChartSpec] {
        Self.deviceID(itemID) == nil ? historyCharts : []
    }

    /// The device address in a device item's id, or nil for the Battery item.
    static func deviceID(_ itemID: String) -> String? {
        let prefix = DeviceBatteryModel.itemID("")
        return itemID.hasPrefix(prefix) ? String(itemID.dropFirst(prefix.count)) : nil
    }

    /// The Bluetooth pane of System Settings, which "Open Bluetooth Settings…" opens.
    static let bluetoothSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")
        ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")

    /// The Charge chart, then the signed Power chart.
    public var historyCharts: [HistoryChartSpec] {
        let chargeLabel = LocalizedStringResource("Charge", bundle: .batteryFeature)
        let powerLabel = LocalizedStringResource("Power", bundle: .batteryFeature)
        let charge = HistoryLine(seriesKey: "battery.charge", label: chargeLabel, color: GaugeColor.battery)
        let power = HistoryLine(seriesKey: "battery.power", label: powerLabel, color: GaugeColor.batteryPower)
        return [
            HistoryChartSpec(
                id: "battery.charge", title: chargeLabel, layout: .lines([charge]), scale: .fixed(0...1),
                format: { Formatters.percent($0) }),
            HistoryChartSpec(
                id: "battery.power", title: powerLabel, layout: .lines([power]), scale: .signedPeak(floor: 10),
                format: { BatteryText.signedPower($0) }),
        ]
    }

    /// The latest sample's values, once each, while the feature runs and its data is current.
    public func historyValues() -> [HistoryValue] {
        guard subscription != nil, model.status == .ok, let snapshot = model.snapshot,
            historyFreshness.isFresh(model.sampleStamp)
        else { return [] }
        return Self.historyValues(snapshot)
    }

    /// `battery.charge`, and `battery.power` (signed: + charging, − discharging) when known.
    static func historyValues(_ snapshot: BatterySnapshot) -> [HistoryValue] {
        let power = snapshot.batteryWatts.map { [HistoryValue("battery.power", $0)] } ?? []
        return ([HistoryValue("battery.charge", snapshot.charge)] + power).filter { $0.value.isFinite }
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

    /// "Open Bluetooth Settings…" under a device's dropdown, the Battery commands otherwise.
    public func menuItems(for itemID: String) -> [DropdownMenuItem] {
        guard Self.deviceID(itemID) != nil else { return menuItems }
        let openSettings = DropdownMenuItem(
            id: "bluetoothSettings",
            title: LocalizedStringResource("Open Bluetooth Settings…", bundle: .batteryFeature)
        ) {
            if !NSWorkspace.shared.open(Self.bluetoothSettingsURL) {
                Self.logger.error("Couldn't open Bluetooth Settings")
            }
        }
        return [openSettings]
    }

    /// Samples on every tick of `sampler`, and once right away.
    /// Calling it again replaces the previous subscription.
    public func start(sampler: Sampler) {
        subscription = sampler.subscribe { [weak self] in
            await self?.sample(forceReport: false)
        }
        sampleNow()
    }

    /// Reads the battery, and devices while any is chosen or the dropdown lists them.
    private func sample(forceReport: Bool) async {
        if hasBattery { await model.sample() }
        if forceReport || isDetailOpen || !devices.chosenIDs.isEmpty {
            // Never wait for the Bluetooth report here: every feature shares the sampler.
            await devices.refresh(forceReport: forceReport, waitForReport: false)
        }
    }

    /// Stops sampling.
    public func stop() {
        subscription?.cancel()
        subscription = nil
    }

    /// Samples right away so the dropdown opens with fresh values.
    public func detailDidOpen() {
        isDetailOpen = true
        sampleNow(forceReport: true)
    }

    /// Stops refreshing devices that are listed only while the dropdown is open.
    public func detailDidClose() {
        isDetailOpen = false
    }

    /// Takes a sample now instead of waiting up to one interval for the next tick.
    private func sampleNow(forceReport: Bool = false) {
        Task { [weak self] in await self?.sample(forceReport: forceReport) }
    }
}
