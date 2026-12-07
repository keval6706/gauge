import AppKit
import Foundation
import SwiftUI
import Testing

@testable import NetworkFeature

@Suite @MainActor struct NetworkSettingsViewTests {
    private let location = FakeLocationAccess()

    private func makeView(
        showWiFiName: Bool, denied: Bool, test: String = #function
    ) throws -> NetworkSettingsView {
        let preferences = NetworkPreferences(
            defaults: try testDefaults(test, variant: "\(showWiFiName)\(denied)"))
        preferences.showWiFiName = showWiFiName
        location.isDenied = denied
        return NetworkSettingsView(preferences: preferences, locationAccess: location)
    }

    @Test(arguments: [(false, false, false), (false, true, false), (true, false, false), (true, true, true)])
    func locationOffNoteShowsOnlyWhenTheNameIsOnButLocationIsDenied(
        _ showWiFiName: Bool, _ denied: Bool, _ expected: Bool
    ) throws {
        #expect(try makeView(showWiFiName: showWiFiName, denied: denied).showsLocationOffNote == expected)
    }

    @Test func locationIsNotAskedWhileTheNameIsOff() throws {
        let view = try makeView(showWiFiName: false, denied: true)
        _ = view.showsLocationOffNote
        #expect(location.deniedReads == 0)
        #expect(location.requestCount == 0)
    }

    @Test func privacySettingsURLOpensLocationServices() {
        #expect(
            NetworkSettingsView.locationPrivacyURL.absoluteString
                == "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
    }

    @Test func rendersWithTheNote() throws {
        let view = try makeView(showWiFiName: true, denied: true)
        #expect(NSHostingView(rootView: Form { view }).fittingSize.height > 0)
    }
}

@Suite @MainActor struct NetworkPublicAddressSettingTests {
    @Test func footnoteNamesTheService() {
        #expect(
            String(localized: NetworkSettingsView.publicAddressFootnote)
                == """
                Gauge asks freeipapi.com for your public addresses when you open the Network dropdown, \
                and api64.ipify.org for the IPv6 address only when freeipapi.com can't answer.
                """)
    }
}
