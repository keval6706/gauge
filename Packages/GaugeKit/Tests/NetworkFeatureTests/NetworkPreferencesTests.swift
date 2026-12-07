import Foundation
import Testing

@testable import NetworkFeature

@Suite @MainActor struct NetworkPreferencesTests {
    @Test func preferencesDefaultAndPersist() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = NetworkPreferences(defaults: defaults)
        #expect(!preferences.showWiFiName)
        #expect(preferences.showInactiveAdapters)
        #expect(!preferences.showPublicAddress)

        preferences.showWiFiName = true
        preferences.showInactiveAdapters = false
        preferences.showPublicAddress = true
        #expect(defaults.object(forKey: "network.showWiFiName") as? Bool == true)
        #expect(defaults.object(forKey: "network.showInactiveAdapters") as? Bool == false)
        #expect(defaults.object(forKey: "network.showPublicAddress") as? Bool == true)
        let reloaded = NetworkPreferences(defaults: defaults)
        #expect(reloaded.showWiFiName)
        #expect(!reloaded.showInactiveAdapters)
        #expect(reloaded.showPublicAddress)
    }

    @Test func reportsEveryStoredChange() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = NetworkPreferences(defaults: defaults)
        var changes = 0
        preferences.onChange = { changes += 1 }
        preferences.showWiFiName = true
        preferences.showInactiveAdapters = false
        preferences.showPublicAddress = true
        #expect(changes == 3)
    }
}
