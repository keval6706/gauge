import AppKit
import GaugeCore
import Testing

@testable import BatteryFeature

/// Pins the menu bar battery symbol: the level rounded to the nearest quarter, or the
/// charging bolt.
@Suite @MainActor struct BatteryMenuBarSymbolTests {
    @Test(arguments: [
        (0.0, "battery.0percent"), (0.12, "battery.0percent"), (0.125, "battery.25percent"),
        (0.3, "battery.25percent"), (0.5, "battery.50percent"), (0.62, "battery.50percent"),
        (0.63, "battery.75percent"), (0.8, "battery.75percent"), (0.87, "battery.75percent"),
        (0.875, "battery.100percent"), (1.0, "battery.100percent"),
    ])
    func dischargingShowsTheNearestLevel(charge: Double, symbol: String) {
        #expect(BatteryMonitor.menuBarSymbolName(charge: charge, state: .discharging) == symbol)
    }

    @Test(arguments: [ChargingState.notCharging, .charged])
    func onPowerButNotChargingShowsTheLevel(state: ChargingState) {
        #expect(BatteryMonitor.menuBarSymbolName(charge: 0.8, state: state) == "battery.75percent")
    }

    @Test(arguments: [0.0, 0.5, 1.0])
    func chargingShowsTheBolt(charge: Double) {
        #expect(BatteryMonitor.menuBarSymbolName(charge: charge, state: .charging) == "battery.100percent.bolt")
    }

    @Test(arguments: [-0.5, 1.7, .nan, .infinity])
    func outOfRangeChargeIsClamped(charge: Double) {
        let symbol = BatteryMonitor.menuBarSymbolName(charge: charge, state: .discharging)
        #expect(["battery.0percent", "battery.100percent"].contains(symbol))
    }

    @Test func everySymbolExistsOnThisSystem() {
        let charges = stride(from: 0.0, through: 1.0, by: 0.05)
        let names =
            charges.map { BatteryMonitor.menuBarSymbolName(charge: $0, state: .discharging) }
            + ["battery.100percent.bolt"]
        for name in Set(names) {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name)")
        }
    }

    @Test func readingCarriesTheLevelSymbol() async {
        let reader = FakeBatteryReader(
            Array(repeating: .success(batterySnapshot(charge: 0.8, state: .discharging)), count: 10))
        let monitor = BatteryMonitor(reader: reader)
        await monitor.model.sample()
        #expect(BatteryMonitor.menuBarReading(monitor.model).symbolName == "battery.75percent")
    }

    @Test func readingWithoutDataKeepsTheItemSymbol() {
        let monitor = BatteryMonitor(reader: FakeBatteryReader([]))
        #expect(BatteryMonitor.menuBarReading(monitor.model).symbolName == nil)
        #expect(BatteryMonitor.symbolName == "battery.100percent")
    }
}
