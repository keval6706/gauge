import Testing

@testable import SystemKit

@Suite struct CPUTopologyTests {
    @Test func parsesKnownChip() {
        let t = CPUTopology.parse(brand: "Apple M4 Max", perfLevel0: 10, perfLevel1: 4, logicalFallback: 14)
        #expect(t == CPUTopology(chipName: "Apple M4 Max", performanceCores: 10, efficiencyCores: 4))
        #expect(t.coreCount == 14)
        #expect(t.coreKind(atIndex: 0) == .efficiency)
        #expect(t.coreKind(atIndex: 3) == .efficiency)
        #expect(t.coreKind(atIndex: 4) == .performance)
    }

    @Test func unknownTopologyFallsBack() {
        let t = CPUTopology.parse(brand: nil, perfLevel0: nil, perfLevel1: nil, logicalFallback: 8)
        #expect(t.chipName == "Apple Silicon")
        #expect(t.performanceCores == 8)
        #expect(t.efficiencyCores == 0)
        #expect(t.coreKind(atIndex: 7) == .performance)
    }

    @Test func zeroPerfLevelsFallBack() {
        let t = CPUTopology.parse(brand: "", perfLevel0: 0, perfLevel1: 0, logicalFallback: 4)
        #expect(t == CPUTopology(chipName: "Apple Silicon", performanceCores: 4, efficiencyCores: 0))
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func currentMatchesCoreTicks() throws {
        #expect(CPUTopology.current().coreCount == (try HostCPU.perCoreTicks()).count)
    }
}
