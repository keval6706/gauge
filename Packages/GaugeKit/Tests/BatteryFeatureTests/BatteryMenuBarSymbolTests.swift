import AppKit
import GaugeCore
import GaugeUI
import Testing

@testable import BatteryFeature

/// Pins the menu bar battery glyph: the level rounded to the nearest quarter, with a bolt
/// while charging and a plug while plugged in but not charging.
@Suite @MainActor struct BatteryMenuBarSymbolTests {
    @Test(arguments: [
        (0.0, "battery.0percent"), (0.12, "battery.0percent"), (0.125, "battery.25percent"),
        (0.3, "battery.25percent"), (0.5, "battery.50percent"), (0.62, "battery.50percent"),
        (0.63, "battery.75percent"), (0.8, "battery.75percent"), (0.87, "battery.75percent"),
        (0.875, "battery.100percent"), (1.0, "battery.100percent"),
    ])
    func everyLevelRoundsToTheNearestQuarter(charge: Double, symbol: String) {
        for (onAC, charging) in [(false, false), (true, true), (true, false)] {
            let glyph = BatteryGlyph.for(level: charge, isOnACPower: onAC, isCharging: charging)
            #expect(glyph.levelSymbol == symbol)
        }
    }

    @Test func onBatteryShowsTheLevelAlone() {
        let glyph = BatteryGlyph.for(level: 0.8, isOnACPower: false, isCharging: false)
        #expect(glyph == BatteryGlyph(levelSymbol: "battery.75percent", overlay: .none))
    }

    @Test(arguments: [0.0, 0.25, 0.5, 1.0])
    func chargingKeepsTheLevelAndAddsTheBolt(charge: Double) {
        let glyph = BatteryGlyph.for(level: charge, isOnACPower: true, isCharging: true)
        #expect(glyph.overlay == .bolt)
        #expect(glyph.levelSymbol == "battery.\(Int(charge * 100))percent")
    }

    @Test func pluggedInButNotChargingAddsThePlug() {
        let glyph = BatteryGlyph.for(level: 0.8, isOnACPower: true, isCharging: false)
        #expect(glyph == BatteryGlyph(levelSymbol: "battery.75percent", overlay: .plug))
    }

    @Test func fullyChargedOnPowerShowsAFullBatteryWithThePlug() {
        let glyph = BatteryGlyph.for(level: 1.0, isOnACPower: true, isCharging: false)
        #expect(glyph == BatteryGlyph(levelSymbol: "battery.100percent", overlay: .plug))
    }

    @Test(arguments: [-0.5, 1.7, .nan, .infinity])
    func outOfRangeChargeIsClamped(charge: Double) {
        let symbol = BatteryGlyph.for(level: charge, isOnACPower: false, isCharging: false).levelSymbol
        #expect(["battery.0percent", "battery.100percent"].contains(symbol))
    }

    nonisolated private static let overlayCases: [(BatteryGlyph.Overlay, String?)] = [
        (.none, nil), (.bolt, "bolt.fill"), (.plug, "powerplug.fill"),
    ]

    @Test(arguments: overlayCases)
    func overlaySymbols(overlay: BatteryGlyph.Overlay, symbol: String?) {
        #expect(overlay.symbolName == symbol)
    }

    @Test(arguments: [
        (1.0, "gauge.battery.full"), (0.8, "gauge.battery.full"), (0.5, "gauge.battery.half"),
        (0.3, "gauge.battery.low"), (0.0, "gauge.battery.low"),
    ])
    func onBatteryTheGaugeIconFollowsTheLevel(charge: Double, symbol: String) {
        let glyph = BatteryGlyph.for(level: charge, isOnACPower: false, isCharging: false)
        #expect(glyph.symbolName == symbol)
        #expect(GaugeIcon.isGaugeIcon(symbol))
    }

    @Test func onPowerTheGaugeIconShowsTheState() {
        #expect(
            BatteryGlyph.for(level: 0.3, isOnACPower: true, isCharging: true).symbolName == "gauge.battery.charging")
        #expect(
            BatteryGlyph.for(level: 1.0, isOnACPower: true, isCharging: false).symbolName == "gauge.battery.plugged")
    }

    @Test func everySymbolExistsOnThisSystem() {
        let levels = stride(from: 0.0, through: 1.0, by: 0.05)
        let names =
            levels.map { BatteryGlyph.for(level: $0, isOnACPower: false, isCharging: false).levelSymbol }
            + [BatteryGlyph.Overlay.bolt, .plug].compactMap(\.symbolName)
        for name in Set(names) {
            #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name)")
        }
    }

    @Test func overlaySitsInTheBatteryBodyAtAboutSixtyPercentOfItsHeight() {
        let region = BatteryGlyph.bodyRegion
        #expect(region.minX > 0 && region.maxX < 1 && region.minY > 0 && region.maxY < 1)
        #expect((0.55...0.65).contains(BatteryGlyph.overlayHeightFraction))
    }

    /// A power state, the overlay it draws and what VoiceOver reads at 80%.
    struct PowerCase: Sendable, CustomTestStringConvertible {
        let state: ChargingState
        let isOnACPower: Bool
        let symbol: String
        let spoken: String
        var testDescription: String { spoken }
    }

    nonisolated private static let powerCases = [
        PowerCase(state: .discharging, isOnACPower: false, symbol: "gauge.battery.full", spoken: "80%"),
        PowerCase(state: .charging, isOnACPower: true, symbol: "gauge.battery.charging", spoken: "80%, charging"),
        PowerCase(state: .notCharging, isOnACPower: true, symbol: "gauge.battery.plugged", spoken: "80%, plugged in"),
        PowerCase(state: .charged, isOnACPower: true, symbol: "gauge.battery.plugged", spoken: "80%, plugged in"),
    ]

    private func reading(for power: PowerCase) async -> MenuBarReading {
        let snapshot = batterySnapshot(charge: 0.8, state: power.state, isOnACPower: power.isOnACPower)
        let monitor = BatteryMonitor(reader: FakeBatteryReader(Array(repeating: .success(snapshot), count: 10)))
        await monitor.model.sample()
        return BatteryMonitor.menuBarReading(monitor.model)
    }

    @Test(arguments: powerCases)
    func readingCarriesTheGlyph(power: PowerCase) async {
        let reading = await reading(for: power)
        #expect(reading.symbolName == power.symbol)
        #expect(reading.symbolOverlay == nil)
    }

    @Test(arguments: powerCases)
    func voiceOverReadsTheState(power: PowerCase) async {
        let reading = await reading(for: power)
        #expect(MenuBarLabel.accessibilityValueText(for: reading) == power.spoken)
    }

    @Test func readingWithoutDataKeepsTheItemSymbol() {
        let monitor = BatteryMonitor(reader: FakeBatteryReader([]))
        let reading = BatteryMonitor.menuBarReading(monitor.model)
        #expect(reading.symbolName == nil)
        #expect(reading.symbolOverlay == nil)
        #expect(MenuBarLabel.accessibilityValueText(for: reading) == "No data")
        #expect(BatteryMonitor.symbolName == "gauge.battery.full")
    }
}
