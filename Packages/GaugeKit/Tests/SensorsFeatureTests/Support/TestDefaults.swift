import Foundation
import Testing

/// An empty defaults suite named after the calling test (and `variant`, for parameterized tests).
///
/// The name is stable rather than a UUID: macOS keeps a plist for every suite written,
/// even after `removePersistentDomain(forName:)`, so each test reuses one file instead of
/// leaving a new one in ~/Library/Preferences on every run. The domain is cleared first,
/// and callers clear it again with `removePersistentDomain(forName:)` when the test ends.
func testDefaults(
    _ test: String = #function, variant: String = ""
) throws -> (UserDefaults, String) {
    let id = (test + variant).filter { $0.isLetter || $0.isNumber }
    let name = "test.gauge.SensorsFeatureTests.\(id)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    return (defaults, name)
}
