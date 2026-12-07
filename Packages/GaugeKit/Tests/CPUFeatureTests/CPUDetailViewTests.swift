import SystemKit
import Testing

@testable import CPUFeature

@Suite @MainActor struct CPUDetailViewTests {
    @Test func headerContextNamesTheChipAndCoreCount() {
        let topology = CPUTopology(chipName: "Apple M4 Max", performanceCores: 10, efficiencyCores: 4)
        #expect(CPUDetailView.context(for: topology) == "Apple M4 Max · 14 cores")
        let single = CPUTopology(chipName: "Apple Silicon", performanceCores: 1, efficiencyCores: 0)
        #expect(CPUDetailView.context(for: single) == "Apple Silicon · 1 core")
    }
}
