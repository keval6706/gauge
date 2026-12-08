import Foundation
import GaugeCore
import Testing

@testable import BatteryFeature

/// Pins how device readings are refreshed, remembered and announced.
@MainActor
@Suite(.serialized)
final class DeviceBatteryModelTests {
    private typealias Fixture = BluetoothReportFixture
    private let defaults: UserDefaults
    private let settings: SettingsStore
    private let reader = FakeDeviceBatteryReader()
    private let start = ContinuousClock.now
    private var elapsed: Duration = .zero

    init() throws {
        defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
        settings = SettingsStore(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.DeviceBatteryModelTests"

    private func makeModel() -> DeviceBatteryModel {
        DeviceBatteryModel(reader: reader, settings: settings) { [unowned self] in self.start + self.elapsed }
    }

    @Test func firstSeenDeviceIsRemembered() async {
        reader.reportData = Fixture.report(connected: [Fixture.mouse])
        reader.hid = [Fixture.mouseHID()]
        await makeModel().refresh(forceReport: false)
        #expect(settings.knownDevices[Fixture.mouseAddress] == KnownDevice(name: Fixture.mouseName, kind: "mouse"))
    }

    @Test func chosenButDisconnectedDeviceIsNamedButNotPresent() async throws {
        settings.knownDevices = [Fixture.mouseAddress: KnownDevice(name: Fixture.mouseName, kind: "mouse")]
        let model = makeModel()
        model.setChosen(true, Fixture.mouseAddress)
        await model.refresh(forceReport: false)
        #expect(model.chosenIDs == [Fixture.mouseAddress])
        let item = try #require(DeviceMenuBarItems.items(model: model, settings: settings).first)
        #expect(String(localized: item.title) == Fixture.mouseName)
        #expect(item.isPresent == false)
    }

    @Test func reportIsReadAtMostEvery30Seconds() async {
        let model = makeModel()
        await model.refresh(forceReport: false)
        elapsed = .seconds(10)
        await model.refresh(forceReport: false)
        #expect(reader.reportCount == 1)
        elapsed = .seconds(31)
        await model.refresh(forceReport: false)
        #expect(reader.reportCount == 2)
        await model.refresh(forceReport: true)
        #expect(reader.reportCount == 3)
    }

    @Test func connectingAChosenDeviceFiresOnChangeOnce() async {
        settings.knownDevices = [Fixture.mouseAddress: KnownDevice(name: Fixture.mouseName, kind: "mouse")]
        let model = makeModel()
        model.setChosen(true, Fixture.mouseAddress)
        await model.refresh(forceReport: false)
        var changes = 0
        model.onChange = { changes += 1 }
        reader.reportData = Fixture.report(connected: [Fixture.mouse])
        reader.hid = [Fixture.mouseHID()]
        await model.refresh(forceReport: true)
        await model.refresh(forceReport: true)
        #expect(changes == 1)
        #expect(model.connected.map(\.id) == [Fixture.mouseAddress])
    }

    @Test func levelChangesDoNotFireOnChange() async {
        reader.reportData = Fixture.report(connected: [Fixture.mouse])
        reader.hid = [Fixture.mouseHID(percent: 50)]
        let model = makeModel()
        await model.refresh(forceReport: false)
        var changes = 0
        model.onChange = { changes += 1 }
        reader.hid = [Fixture.mouseHID(percent: 40)]
        await model.refresh(forceReport: false)
        #expect(changes == 0)
        #expect(model.connected.first?.level == 0.4)
    }

    @Test func choosingADeviceFiresOnChange() {
        let model = makeModel()
        var changes = 0
        model.onChange = { changes += 1 }
        model.setChosen(true, Fixture.mouseAddress)
        #expect(changes == 1)
        #expect(model.isChosen(Fixture.mouseAddress))
        #expect(settings.isEnabled(itemID: "battery.device.\(Fixture.mouseAddress)", default: false))
    }
}

/// Pins the Devices list on the Battery page: every connected device and every chosen one,
/// by name, so switching one on or off never moves its row.
@MainActor
@Suite(.serialized)
final class DeviceSettingsRowsTests {
    private typealias Fixture = BluetoothReportFixture
    private let defaults: UserDefaults
    private let settings: SettingsStore
    private let reader = FakeDeviceBatteryReader()

    init() throws {
        defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
        settings = SettingsStore(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.DeviceSettingsRowsTests"

    @Test func listsConnectedAndChosenDevicesByName() async {
        settings.knownDevices = [
            Fixture.budsAddress: KnownDevice(name: Fixture.budsName, kind: "headphones"),
            "11:22:33:44:55:66": KnownDevice(name: "Old Keyboard", kind: "keyboard"),
        ]
        reader.reportData = Fixture.report(connected: [Fixture.mouse])
        reader.hid = [Fixture.mouseHID()]
        let model = DeviceBatteryModel(reader: reader, settings: settings)
        model.setChosen(true, Fixture.budsAddress)
        await model.refresh(forceReport: true)
        let rows = DeviceSettingsRows.rows(devices: model, settings: settings)
        #expect(rows.map(\.name) == [Fixture.budsName, Fixture.mouseName])
        #expect(rows.map(\.level) == [nil, 0.5])
    }

    @Test func switchingADeviceOnKeepsItsRow() async {
        reader.reportData = Fixture.report(connected: [Fixture.mouse])
        reader.hid = [Fixture.mouseHID()]
        let model = DeviceBatteryModel(reader: reader, settings: settings)
        await model.refresh(forceReport: true)
        model.setChosen(true, Fixture.mouseAddress)
        #expect(DeviceSettingsRows.rows(devices: model, settings: settings).map(\.id) == [Fixture.mouseAddress])
        #expect(model.isChosen(Fixture.mouseAddress))
    }
}
