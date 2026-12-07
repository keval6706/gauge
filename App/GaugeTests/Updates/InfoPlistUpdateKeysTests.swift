import Foundation
import Testing

@testable import Gauge

/// Pins the Info.plist keys that decide what Sparkle sends and when. In a hosted test
/// `Bundle.main` is Gauge.app.
struct InfoPlistUpdateKeysTests {
    @Test func consentIsLeftToSparkle() {
        let info = Bundle.main.infoDictionary ?? [:]
        // Sparkle asks on the second launch.
        #expect(info["SUEnableAutomaticChecks"] == nil)
        // Nothing beyond the appcast request is sent.
        #expect(info["SUEnableSystemProfiling"] == nil)
        // One source for the feed: UpdateConfiguration.
        #expect(info["SUFeedURL"] == nil)
        #expect(info["SUPublicEDKey"] is String)
    }

    @Test func archivesAreVerifiedBeforeExtraction() {
        let info = Bundle.main.infoDictionary ?? [:]
        #expect(info["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
    }
}
