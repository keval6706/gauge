import Foundation
import Testing

@testable import MemoryFeature

@Suite @MainActor struct MemoryPreferencesTests {
    private func freshDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "test.\(UUID())"))
    }

    @Test func preferencesDefaultsAndValidation() throws {
        let defaults = try freshDefaults()
        #expect(MemoryPreferences(defaults: defaults).topProcessCount == 5)

        defaults.set(7, forKey: "memory.topProcessCount")
        #expect(MemoryPreferences(defaults: defaults).topProcessCount == 5)
    }

    @Test func changesPersistUnderTheirKey() throws {
        let defaults = try freshDefaults()
        let preferences = MemoryPreferences(defaults: defaults)
        preferences.topProcessCount = 0
        #expect(defaults.object(forKey: "memory.topProcessCount") as? Int == 0)
        #expect(MemoryPreferences(defaults: defaults).topProcessCount == 0)
    }

    @Test func rejectsAProcessCountOutsideTheChoices() throws {
        let defaults = try freshDefaults()
        let preferences = MemoryPreferences(defaults: defaults)
        preferences.topProcessCount = 10
        preferences.topProcessCount = 7
        #expect(preferences.topProcessCount == 10)
        #expect(defaults.object(forKey: "memory.topProcessCount") as? Int == 10)
    }

    @Test func reportsEveryStoredChangeOnce() throws {
        let preferences = MemoryPreferences(defaults: try freshDefaults())
        var changes = 0
        preferences.onChange = { changes += 1 }
        preferences.topProcessCount = 3
        #expect(changes == 1)
        preferences.topProcessCount = 7
        #expect(changes == 1)
        preferences.topProcessCount = 0
        #expect(changes == 2)
    }

    @Test func offersNoneThreeFiveAndTen() {
        #expect(MemoryPreferences.topProcessCountChoices == [0, 3, 5, 10])
    }
}
