import Testing

@testable import NetworkFeature

/// Placeholder until the Network feature's own tests replace this file.
@Suite @MainActor struct NetworkMonitorTests {
    @Test func placeholderHasTheFeatureID() {
        #expect(NetworkMonitor.id == "network")
        #expect(NetworkMonitor().menuBarItems.isEmpty)
    }
}
