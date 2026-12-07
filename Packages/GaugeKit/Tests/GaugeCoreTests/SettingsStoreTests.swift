import Foundation
import Testing

@testable import GaugeCore

@Suite @MainActor struct SettingsStoreTests {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let name = "test.gauge.\(UUID())"
        return (try #require(UserDefaults(suiteName: name)), name)
    }

    @Test func settingsDefaultsAndValidation() throws {
        let (d, name) = try makeDefaults()
        defer { d.removePersistentDomain(forName: name) }
        let s = SettingsStore(defaults: d)
        #expect(s.isEnabled(itemID: "cpu", default: true))
        s.setEnabled(false, itemID: "cpu")
        #expect(!s.isEnabled(itemID: "cpu", default: true))
        #expect(s.interval == .seconds(2))
        d.set(7, forKey: "sampling.intervalSeconds")
        #expect(s.interval == .seconds(2))
        s.interval = .seconds(5)
        #expect(s.interval == .seconds(5))
        #expect(s.temperatureUnit == .celsius)
    }

    @Test func invalidIntervalIsIgnored() throws {
        let (d, name) = try makeDefaults()
        defer { d.removePersistentDomain(forName: name) }
        let s = SettingsStore(defaults: d)
        s.interval = .seconds(5)
        s.interval = .seconds(3)
        #expect(s.interval == .seconds(5))
        #expect(d.integer(forKey: "sampling.intervalSeconds") == 5)
    }

    @Test func temperatureUnitPersistsAndFallsBack() throws {
        let (d, name) = try makeDefaults()
        defer { d.removePersistentDomain(forName: name) }
        let s = SettingsStore(defaults: d)
        s.temperatureUnit = .fahrenheit
        #expect(d.string(forKey: "display.temperatureUnit") == "fahrenheit")
        #expect(SettingsStore(defaults: d).temperatureUnit == .fahrenheit)
        d.set("kelvin", forKey: "display.temperatureUnit")
        #expect(s.temperatureUnit == .celsius)
    }

    @Test func itemKeyFormat() throws {
        let (d, name) = try makeDefaults()
        defer { d.removePersistentDomain(forName: name) }
        let s = SettingsStore(defaults: d)
        s.setEnabled(true, itemID: "gpu")
        #expect(d.object(forKey: "item.gpu.enabled") as? Bool == true)
    }
}

extension SettingsStoreTests {
    @Test func styleRoundTripsAndDefaults() throws {
        let (d, name) = try makeDefaults()
        defer { d.removePersistentDomain(forName: name) }
        let s = SettingsStore(defaults: d)
        #expect(s.style(itemID: "cpu", default: .value) == .value)
        s.setStyle(.ring, itemID: "cpu")
        #expect(s.style(itemID: "cpu", default: .value) == .ring)
        d.set("bogus", forKey: "item.cpu.style")
        #expect(s.style(itemID: "cpu", default: .graph) == .graph)
    }
}
