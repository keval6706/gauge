import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The Memory dropdown: used memory in the header, then a pressure graph, the breakdown
/// with swap, and the largest processes (spec §5.1, §5.2). Copies `CPUDetailView`'s structure.
struct MemoryDetailView: View {
    /// The tiles the dropdown can show, top to bottom.
    enum TileKind: Equatable {
        case pressure, breakdown, processes
    }

    let model: MemoryModel
    /// How many processes the Top Processes tile lists; 0 hides it.
    let topProcessCount: Int

    init(model: MemoryModel, topProcessCount: Int) {
        self.model = model
        self.topProcessCount = topProcessCount
    }

    private var usage: MemoryUsage? { model.displayedUsage }
    /// Loading until the first sample arrives; unavailable only on a failed read.
    private var loadState: LoadState { LoadState(status: model.status, hasData: usage != nil) }

    var body: some View {
        DropdownContainer {
            DropdownHeader(
                title: LocalizedStringResource("Memory", bundle: .memoryFeature),
                context: usage.map(Self.context(for:)),
                value: usage.map { Formatters.percent($0.usedFraction) }, unit: nil,
                isLoading: loadState == .loading)
        } content: {
            ForEach(Self.visibleTiles(topProcessCount: topProcessCount), id: \.self) { tile in
                switch tile {
                case .pressure:
                    MemoryPressureTile(
                        usage: usage, pressure: model.displayedPressure, history: model.pressureHistory.elements,
                        loadState: loadState)
                case .breakdown:
                    MemoryBreakdownTile(usage: usage, swap: model.displayedSwap, loadState: loadState)
                case .processes:
                    MemoryProcessesTile(
                        processes: Array(model.topProcesses.prefix(topProcessCount)),
                        loadState: model.processesLoadState)
                }
            }
        }
    }

    /// The tiles to show: pressure and breakdown always, Top Processes when `topProcessCount` is above 0.
    static func visibleTiles(topProcessCount: Int) -> [TileKind] {
        [.pressure, .breakdown] + (topProcessCount > 0 ? [.processes] : [])
    }

    /// The header's context line, for example "7 GB of 16 GB used".
    static func context(for usage: MemoryUsage) -> String {
        let used = Formatters.bytes(Int64(clamping: usage.usedBytes), style: .memory)
        let total = Formatters.bytes(Int64(clamping: usage.physicalBytes), style: .memory)
        return String(localized: "\(used) of \(total) used", bundle: .module)
    }
}
