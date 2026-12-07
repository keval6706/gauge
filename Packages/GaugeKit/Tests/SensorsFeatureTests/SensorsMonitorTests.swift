import Testing

@testable import SensorsFeature

/// Placeholder until the Sensors feature's own tests replace this file.
@Suite @MainActor struct SensorsMonitorTests {
    @Test func placeholderHasTheFeatureID() {
        #expect(SensorsMonitor.id == "sensors")
        #expect(SensorsMonitor().menuBarItems.isEmpty)
    }
}
