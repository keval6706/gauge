import GaugeUI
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

    @Test func visibleTilesFollowThePreferences() {
        #expect(CPUDetailView.visibleTiles(showCores: true, topProcessCount: 5) == [.history, .cores, .processes])
        #expect(CPUDetailView.visibleTiles(showCores: false, topProcessCount: 3) == [.history, .processes])
        #expect(CPUDetailView.visibleTiles(showCores: true, topProcessCount: 0) == [.history, .cores])
        #expect(CPUDetailView.visibleTiles(showCores: false, topProcessCount: 0) == [.history])
    }

    @Test func coresQualifierCountsEachGroup() {
        let grouped = CPUTopology(chipName: "Apple M4 Max", performanceCores: 10, efficiencyCores: 4)
        #expect(CPUCoresTile.qualifier(for: grouped) == "10 Performance · 4 Efficiency")
        let ungrouped = CPUTopology(chipName: "VM", performanceCores: 8, efficiencyCores: 0)
        #expect(CPUCoresTile.qualifier(for: ungrouped) == nil)
    }

    @Test func loadingSpinnerReservesAboutThreeRows() {
        let rows = Double(CPUProcessesTile.loadingRowCount)
        #expect(abs(Double(CPUProcessesTile.loadingHeight) - (rows * 18 + (rows - 1) * 8)) < 0.001)
    }

    @Test func processesQualifierNamesTheUnit() {
        #expect(CPUProcessesTile.qualifier == "% CPU")
    }
}
