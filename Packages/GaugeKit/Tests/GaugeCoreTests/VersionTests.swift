import Testing

@testable import GaugeCore

@Suite struct VersionTests {
    @Test func versionIsSemver() {
        #expect(GaugeCore.version.split(separator: ".").count == 3)
    }
}
