import Foundation
import Testing

@testable import CPUFeature

@Suite @MainActor struct CPUPreferencesTests {
    @Test func preferencesDefaultsAndValidation() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = CPUPreferences(defaults: defaults)
        #expect(preferences.showCores)
        #expect(preferences.topProcessCount == 5)

        defaults.set(7, forKey: "cpu.topProcessCount")
        #expect(CPUPreferences(defaults: defaults).topProcessCount == 5)
    }

    @Test func changesPersistUnderTheirKeys() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = CPUPreferences(defaults: defaults)
        preferences.showCores = false
        preferences.topProcessCount = 0

        #expect(defaults.object(forKey: "cpu.showCores") as? Bool == false)
        #expect(defaults.object(forKey: "cpu.topProcessCount") as? Int == 0)
        let reloaded = CPUPreferences(defaults: defaults)
        #expect(!reloaded.showCores)
        #expect(reloaded.topProcessCount == 0)
    }

    @Test func rejectsAProcessCountOutsideTheChoices() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = CPUPreferences(defaults: defaults)
        preferences.topProcessCount = 10
        preferences.topProcessCount = 4
        #expect(preferences.topProcessCount == 10)
        #expect(defaults.object(forKey: "cpu.topProcessCount") as? Int == 10)
    }

    @Test func reportsEveryStoredChangeButNotRejectedOnes() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = CPUPreferences(defaults: defaults)
        var changes = 0
        preferences.onChange = { changes += 1 }
        preferences.topProcessCount = 3
        preferences.showCores = false
        preferences.topProcessCount = 7
        #expect(changes == 2)
    }

    @Test func offersNoneThreeFiveAndTen() {
        #expect(CPUPreferences.topProcessCountChoices == [0, 3, 5, 10])
    }
}
