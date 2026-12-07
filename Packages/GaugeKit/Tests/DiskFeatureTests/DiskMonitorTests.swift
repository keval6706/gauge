import Testing

@testable import DiskFeature

/// Placeholder until the Disk feature's own tests replace this file.
@Suite @MainActor struct DiskMonitorTests {
    @Test func placeholderHasTheFeatureID() {
        #expect(DiskMonitor.id == "disk")
        #expect(DiskMonitor().menuBarItems.isEmpty)
    }
}
