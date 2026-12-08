import GaugeCore
import GaugeUI
import SwiftUI

/// The menu bar items of chosen Bluetooth devices: one per device, present while it is
/// connected, drawn as Symbol & Value and set up on the Battery page.
@MainActor
enum DeviceMenuBarItems {
    /// The item id under which the warning every device shares is saved.
    static let warningSettingsID = "battery.devices"

    /// When a device turns red: below 20 % by default, adjustable from 5 % to 50 %.
    static let warningRule = WarningRule(
        comparison: .below, range: 0.05...0.5, step: 0.05, defaultThreshold: 0.2, defaultEnabled: true)

    /// One item per chosen device, in name order.
    static func items(model: DeviceBatteryModel, settings: SettingsStore) -> [MenuBarItem] {
        let known = settings.knownDevices
        return model.chosenIDs.compactMap { id in
            known[id].map { item(id: id, known: $0, model: model) }
        }
    }

    private static func item(id: String, known: KnownDevice, model: DeviceBatteryModel) -> MenuBarItem {
        let kind = DeviceKind(rawValue: known.kind) ?? .other
        let name = LocalizedStringResource("\(known.name)")
        return MenuBarItem(
            id: DeviceBatteryModel.itemID(id), title: name, caption: name,
            symbolName: symbolName(kind: kind, name: known.name), tint: .blue, defaultEnabled: false,
            supportedStyles: [.value], warningRule: warningRule,
            formatThreshold: { Formatters.percent($0) }, warningSettingsID: warningSettingsID,
            isPresent: model.device(id) != nil, hasSettingsPage: false,
            reading: { [weak model] in reading(model?.device(id), kind: kind, name: known.name) })
    }

    /// The device's level, its symbol, and the level as the warning value.
    static func reading(_ device: DeviceBattery?, kind: DeviceKind, name: String) -> MenuBarReading {
        MenuBarReading(
            valueText: device.map { Formatters.percent($0.level) }, fraction: device?.level,
            warningValue: device?.level, symbolName: symbolName(kind: kind, name: name))
    }

    /// The SF Symbol for a device of `kind` named `name`.
    static func symbolName(kind: DeviceKind, name: String) -> String {
        switch kind {
        case .mouse: "magicmouse"
        case .keyboard: "keyboard"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .headphones where name.localizedCaseInsensitiveContains("AirPods Pro"): "airpodspro"
        case .headphones where name.localizedCaseInsensitiveContains("AirPods"): "airpods"
        case .headphones: "headphones"
        case .other: "battery.100percent"
        }
    }
}
