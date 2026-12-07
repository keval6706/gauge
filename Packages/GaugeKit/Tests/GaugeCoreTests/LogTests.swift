import Testing

@testable import GaugeCore

@Suite struct LogTests {
    @Test func subsystemIsTheAppBundleIdentifier() {
        #expect(Log.subsystem == "io.github.OWNER.gauge")
    }

    @Test func loggerCanBeCreatedForAnyCategory() {
        _ = Log.logger(category: "test")
    }
}
