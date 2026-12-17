import Foundation
import Testing

@testable import SwitcherFeature

/// Pins that macOS's own shortcuts are only forgotten once they are really back on.
@MainActor
struct SystemSwitcherTakeoverTests {
    private static let markerKey = "switcher.suppressedSystemShortcuts"

    private func defaults(_ name: String = #function) throws -> UserDefaults {
        let suite = "takeover-\(name.filter { $0.isLetter })"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func repairTurnsRecordedShortcutsBackOnAndForgetsThem() throws {
        let defaults = try defaults()
        defaults.set([1, 2], forKey: Self.markerKey)
        var turnedOn: [Int32] = []
        SystemSwitcherTakeover(defaults: defaults) { hotKey, enabled in
            if enabled { turnedOn.append(hotKey) }
            return true
        }.repairAfterCrash()
        #expect(turnedOn == [1, 2])
        #expect(defaults.object(forKey: Self.markerKey) == nil)
    }

    @Test func repairKeepsShortcutsMacOSRefused() throws {
        let defaults = try defaults()
        defaults.set([1, 2], forKey: Self.markerKey)
        SystemSwitcherTakeover(defaults: defaults) { hotKey, _ in hotKey != 2 }.repairAfterCrash()
        #expect(defaults.array(forKey: Self.markerKey) as? [Int] == [2])
    }

    @Test func repairIgnoresValuesThatAreNotGaugesShortcuts() throws {
        let defaults = try defaults()
        defaults.set([Int.max, -5, 79, 27, "x"] as [Any], forKey: Self.markerKey)
        var turnedOn: [Int32] = []
        SystemSwitcherTakeover(defaults: defaults) { hotKey, _ in
            turnedOn.append(hotKey)
            return true
        }.repairAfterCrash()
        #expect(turnedOn == [27])
        #expect(defaults.object(forKey: Self.markerKey) == nil)
    }

    @Test func restoreWithNothingSuppressedClearsTheRecord() throws {
        let defaults = try defaults()
        defaults.set([1], forKey: Self.markerKey)
        let takeover = SystemSwitcherTakeover(defaults: defaults) { _, _ in true }
        takeover.restore()
        #expect(takeover.suppressed.isEmpty)
        #expect(defaults.object(forKey: Self.markerKey) == nil)
    }
}
