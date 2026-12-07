import Foundation
import Testing

@testable import SensorsFeature

@Suite @MainActor struct SensorsPreferencesTests {
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "test.sensors.\(UUID())"))
    }

    @Test func defaultsShowEveryGroupAndFans() throws {
        let preferences = SensorsPreferences(defaults: try makeDefaults())
        #expect(preferences.hiddenGroups.isEmpty)
        #expect(preferences.showFans)
    }

    @Test func persistsHiddenGroupsAndIgnoresUnknownRawValues() throws {
        let defaults = try makeDefaults()
        defaults.set(["cpu", "bogus"], forKey: "sensors.hiddenGroups")
        #expect(SensorsPreferences(defaults: defaults).hiddenGroups == [.cpu])

        let preferences = SensorsPreferences(defaults: defaults)
        preferences.hiddenGroups = [.battery, .gpu]
        preferences.showFans = false
        let reloaded = SensorsPreferences(defaults: defaults)
        #expect(reloaded.hiddenGroups == [.battery, .gpu])
        #expect(!reloaded.showFans)
    }

    @Test func changesCallOnChange() throws {
        let preferences = SensorsPreferences(defaults: try makeDefaults())
        var calls = 0
        preferences.onChange = { calls += 1 }
        preferences.hiddenGroups = [.soc]
        preferences.showFans = false
        #expect(calls == 2)
    }
}
