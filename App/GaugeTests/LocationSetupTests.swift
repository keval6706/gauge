import Foundation
import Testing

@testable import Gauge

/// Pins what Core Location needs before it will prompt for the Wi-Fi name under the
/// hardened runtime: both usage strings, and the location resource-access entitlement.
struct LocationSetupTests {
    @Test func bothLocationUsageStringsArePresentAndMatch() throws {
        let info = Bundle.main.infoDictionary ?? [:]
        let legacy = try #require(info["NSLocationUsageDescription"] as? String)
        let whenInUse = try #require(info["NSLocationWhenInUseUsageDescription"] as? String)
        #expect(!whenInUse.isEmpty)
        #expect(whenInUse == legacy)
    }

    /// Read from the source file, because test builds aren't signed.
    @Test func hardenedRuntimeMayUseLocation() throws {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Gauge/Gauge.entitlements")
        let plist = try PropertyListSerialization.propertyList(from: try Data(contentsOf: url), format: nil)
        let entitlements = try #require(plist as? [String: Any])
        #expect(entitlements["com.apple.security.personal-information.location"] as? Bool == true)
    }
}
