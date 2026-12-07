import Foundation
import Testing

@testable import SensorsFeature

@Suite @MainActor struct SensorsPreferencesTests {
    @Test func defaultsShowEveryGroupAndFans() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = SensorsPreferences(defaults: defaults)
        #expect(preferences.hiddenGroups.isEmpty)
        #expect(preferences.showFans)
    }

    @Test func persistsHiddenGroupsAndIgnoresUnknownRawValues() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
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
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = SensorsPreferences(defaults: defaults)
        var calls = 0
        preferences.onChange = { calls += 1 }
        preferences.hiddenGroups = [.soc]
        preferences.showFans = false
        #expect(calls == 2)
    }
}
