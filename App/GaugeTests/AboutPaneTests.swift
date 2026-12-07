import AppKit
import Testing

@testable import Gauge

@Suite @MainActor struct AboutPaneTests {
    @Test func iconComesFromTheBundleAsFinderShowsIt() {
        let icon = AboutPane.appIcon(bundlePath: Bundle.main.bundlePath)
        #expect(icon.size.width > 0)
        #expect(icon !== NSApp.applicationIconImage)
        // Already a bitmap, so SwiftUI can't fall back to Icon Services' placeholder.
        #expect(!icon.representations.contains { String(describing: type(of: $0)).contains("ISIcon") })
    }

    @Test func iconFallsBackToTheApplicationIconWithoutABundle() {
        #expect(AboutPane.appIcon(bundlePath: "/private/tmp/gauge-no-such-bundle.app") === NSApp.applicationIconImage)
    }
}
