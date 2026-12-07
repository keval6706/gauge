import Testing

@testable import BatteryFeature

/// Placeholder until the Battery feature's own tests replace this file.
@Suite @MainActor struct BatteryMonitorTests {
    @Test func placeholderHasTheFeatureID() {
        #expect(BatteryMonitor.id == "battery")
        #expect(BatteryMonitor().menuBarItems.isEmpty)
    }
}
