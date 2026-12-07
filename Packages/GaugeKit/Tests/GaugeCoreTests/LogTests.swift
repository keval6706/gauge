import Foundation
import Testing

@testable import GaugeCore

@Suite struct LogTests {
    @Test func subsystemIsTheMainBundleIdentifierWhenThereIsOne() {
        #expect(Log.subsystem(bundleIdentifier: "com.example.fork") == "com.example.fork")
        #expect(Log.subsystem == Log.subsystem(bundleIdentifier: Bundle.main.bundleIdentifier))
    }

    @Test func subsystemFallsBackToTheDefaultIdentifier() {
        #expect(Log.subsystem(bundleIdentifier: nil) == "io.github.keval6706.gauge")
    }

    @Test func loggerCanBeCreatedForAnyCategory() {
        _ = Log.logger(category: "test")
    }
}
