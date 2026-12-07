import Testing

@testable import MemoryFeature

/// Placeholder until the Memory feature's own tests replace this file.
@Suite @MainActor struct MemoryMonitorTests {
    @Test func placeholderHasTheFeatureID() {
        #expect(MemoryMonitor.id == "memory")
        #expect(MemoryMonitor().menuBarItems.isEmpty)
    }
}
