import Foundation
import GaugeCore
import Observation

/// The batteries of connected Bluetooth devices, and which devices the user chose to show.
///
/// Accessory levels are read on every refresh; the Bluetooth report, which costs a child
/// process, at most every ``reportInterval`` unless asked for. A device is chosen when its
/// menu bar item (`battery.device.<address>`) is enabled.
@MainActor
@Observable
final class DeviceBatteryModel {
    /// How often the Bluetooth report is read at most.
    static let reportInterval: Duration = .seconds(30)

    /// The connected devices that report a level, sorted by name.
    private(set) var connected: [DeviceBattery] = []
    /// Called when a device connects or goes away, or is chosen or removed; not when a
    /// level changes.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    @ObservationIgnored private let reader: any DeviceBatteryReading
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let now: () -> ContinuousClock.Instant
    @ObservationIgnored private var report: Data?
    @ObservationIgnored private var reportTime: ContinuousClock.Instant?
    /// Bumped by `setChosen`, so views reading ``chosenIDs`` update.
    private var choiceStamp = 0

    init(
        reader: any DeviceBatteryReading, settings: SettingsStore,
        now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.reader = reader
        self.settings = settings
        self.now = now
    }

    /// The menu bar item id of the device with `id`.
    static func itemID(_ id: String) -> String { "battery.device.\(id)" }

    /// Addresses of the chosen devices macOS has reported, sorted by name.
    var chosenIDs: [String] {
        _ = choiceStamp
        return settings.knownDevices
            .filter { isChosen($0.key) }
            .sorted { $0.value.name.localizedStandardCompare($1.value.name) == .orderedAscending }
            .map(\.key)
    }

    /// Whether the device with `id` is shown in the menu bar.
    func isChosen(_ id: String) -> Bool {
        _ = choiceStamp
        return settings.isEnabled(itemID: Self.itemID(id), default: false)
    }

    /// Shows or hides the device with `id` in the menu bar.
    func setChosen(_ isOn: Bool, _ id: String) {
        guard isChosen(id) != isOn else { return }
        settings.setEnabled(isOn, itemID: Self.itemID(id))
        choiceStamp += 1
        onChange?()
    }

    /// Tells the app a device setting changed, such as the shared warning, so the menu bar
    /// redraws.
    func settingsDidChange() {
        onChange?()
    }

    /// The connected device with `id`, if any.
    func device(_ id: String) -> DeviceBattery? {
        connected.first { $0.id == id }
    }

    /// Reads the levels again, and the Bluetooth report too if it is old or `forceReport`.
    /// A failed report keeps the last one.
    func refresh(forceReport: Bool) async {
        if forceReport || reportTime.map({ now() - $0 >= Self.reportInterval }) ?? true {
            reportTime = now()
            if let fresh = await reader.report() { report = fresh }
        }
        let devices = DeviceBatteryParser.devices(report: report, hid: reader.hidBatteries())
        remember(devices)
        let changed = devices.map(\.id) != connected.map(\.id)
        connected = devices
        if changed { onChange?() }
    }

    /// Saves the name and kind of every connected device, so a chosen one can be named
    /// while it is away.
    private func remember(_ devices: [DeviceBattery]) {
        var known = settings.knownDevices
        for device in devices {
            known[device.id] = KnownDevice(name: device.name, kind: device.kind.rawValue)
        }
        if known != settings.knownDevices { settings.knownDevices = known }
    }
}
