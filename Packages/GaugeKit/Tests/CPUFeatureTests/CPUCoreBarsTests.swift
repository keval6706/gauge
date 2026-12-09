import SystemKit
import Testing

@testable import CPUFeature

@Suite struct CPUCoreBarsTests {
    @Test func performanceGroupComesFirstThenEfficiencyAfterAGap() {
        // Kernel order: efficiency cores first (indices 0, 1), then performance (2, 3, 4).
        let topology = CPUTopology(chipName: "Test", performanceCores: 3, efficiencyCores: 2)
        let bars = CPUCoreBar.bars(perCore: [0.1, 0.2, 0.3, 0.4, 0.5], topology: topology)

        #expect(bars.map(\.kind) == [.performance, .performance, .performance, .efficiency, .efficiency])
        #expect(bars.map(\.fraction) == [0.3, 0.4, 0.5, 0.1, 0.2])
        #expect(bars.map(\.number) == [1, 2, 3, 1, 2])
        let starts = bars.map(\.slot)
        #expect(starts[1] - starts[0] == 1)
        #expect(starts[3] - starts[2] == 1 + CPUCoreBar.groupGap)
        #expect(CPUCoreBar.slotCount(for: bars) == 5 + CPUCoreBar.groupGap)
    }

    @Test func oneUngroupedSetWithoutEfficiencyCores() {
        let topology = CPUTopology(chipName: "VM", performanceCores: 4, efficiencyCores: 0)
        let bars = CPUCoreBar.bars(perCore: [0.1, 0.2, 0.3, 0.4], topology: topology)
        #expect(bars.map(\.kind) == Array(repeating: .performance, count: 4))
        #expect(bars.map(\.slot) == [0, 1, 2, 3])
        #expect(CPUCoreBar.slotCount(for: bars) == 4)
    }

    @Test func unknownLoadShowsEmptyBarsForEveryCore() {
        let topology = CPUTopology(chipName: "Test", performanceCores: 2, efficiencyCores: 1)
        let bars = CPUCoreBar.bars(perCore: nil, topology: topology)
        #expect(bars.map(\.fraction) == [0, 0, 0])
        #expect(bars.map(\.kind) == [.performance, .performance, .efficiency])
    }

    @Test func clampsFractionsToTheChartRange() {
        let topology = CPUTopology(chipName: "Test", performanceCores: 2, efficiencyCores: 0)
        let bars = CPUCoreBar.bars(perCore: [-0.5, 1.5], topology: topology)
        #expect(bars.map(\.fraction) == [0, 1])
    }
}

@Suite struct CPUCoreGroupsTests {
    @Test func twoLabelledGroupsSpanTheirBars() {
        let topology = CPUTopology(chipName: "Test", performanceCores: 3, efficiencyCores: 2)
        let groups = CPUCoreGroup.groups(of: CPUCoreBar.bars(perCore: nil, topology: topology))
        #expect(groups.map(\.kind) == [.performance, .efficiency])
        #expect(groups[0].slots == 0...3)
        #expect(groups[1].slots == (3 + CPUCoreBar.groupGap)...(5 + CPUCoreBar.groupGap))
    }

    @Test func noGroupsWithoutEfficiencyCores() {
        let topology = CPUTopology(chipName: "VM", performanceCores: 4, efficiencyCores: 0)
        #expect(CPUCoreGroup.groups(of: CPUCoreBar.bars(perCore: nil, topology: topology)).isEmpty)
    }
}
