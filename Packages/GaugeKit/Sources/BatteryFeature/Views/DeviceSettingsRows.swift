import GaugeCore
import GaugeUI

/// One row of "Batteries in the Menu Bar": the Mac's own battery or a Bluetooth device.
struct DeviceRowContent: Identifiable, Equatable {
    let id: String
    let name: String
    let symbolName: String
    /// The level; nil while a device is not connected, or while the Mac's charge is unknown.
    let level: Double?
    /// Whether this is the Mac's own battery, whose switch turns the `battery` item on and off.
    var isMacBattery = false
}

/// Which batteries "Batteries in the Menu Bar" lists.
@MainActor
enum DeviceSettingsRows {
    /// The Mac battery's row id; device rows use Bluetooth addresses, which never equal it.
    static let macBatteryRowID = "battery"

    /// The Mac's own battery first, then every connected device and every chosen one (named
    /// from what was remembered while it is away), sorted by name so a row never moves when
    /// its switch changes.
    ///
    /// `macBattery` is nil on a Mac without a battery, otherwise its charge (`.some(nil)`
    /// while unknown).
    static func rows(
        devices: DeviceBatteryModel, settings: SettingsStore, macBattery: Double?? = nil
    ) -> [DeviceRowContent] {
        var rows: [String: DeviceRowContent] = [:]
        let known = settings.knownDevices
        for id in devices.chosenIDs {
            guard let device = known[id] else { continue }
            rows[id] = content(id: id, name: device.name, kind: DeviceKind(rawValue: device.kind) ?? .other, level: nil)
        }
        for device in devices.connected {
            rows[device.id] = content(id: device.id, name: device.name, kind: device.kind, level: device.level)
        }
        let sorted = rows.values.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
        guard let macBattery else { return sorted }
        let mac = DeviceRowContent(
            id: macBatteryRowID, name: String(localized: "Mac Battery", bundle: .module),
            symbolName: BatteryMonitor.symbolName, level: macBattery, isMacBattery: true)
        return [mac] + sorted
    }

    private static func content(id: String, name: String, kind: DeviceKind, level: Double?) -> DeviceRowContent {
        DeviceRowContent(
            id: id, name: name, symbolName: DeviceMenuBarItems.symbolName(kind: kind, name: name), level: level)
    }
}
