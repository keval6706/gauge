import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// One bar in the Cores tile: a core's load and where it sits on the chart.
struct CPUCoreBar: Identifiable, Equatable {
    /// Empty space between the performance and efficiency groups, in bar slots.
    static let groupGap = 0.5

    /// The core's index in kernel order.
    let id: Int
    /// Whether the core is a performance or an efficiency core.
    let kind: CoreKind
    /// The core's position within its group, counted from 1.
    let number: Int
    /// Busy fraction, clamped to 0...1; 0 when unknown.
    let fraction: Double
    /// Left edge of the bar's slot; each slot is one unit wide.
    let slot: Double

    /// Bars for every core, performance group first and then efficiency group, with
    /// ``groupGap`` between them. `perCore` is in kernel order (efficiency cores first);
    /// `nil` gives empty bars for each of the topology's cores.
    static func bars(perCore: [Double]?, topology: CPUTopology) -> [CPUCoreBar] {
        let fractions = perCore ?? Array(repeating: 0, count: topology.coreCount)
        let indices = Array(fractions.indices)
        let performance = indices.filter { topology.coreKind(atIndex: $0) == .performance }
        let efficiency = indices.filter { topology.coreKind(atIndex: $0) == .efficiency }
        let gap = performance.isEmpty || efficiency.isEmpty ? 0 : groupGap
        let groups = [
            (CoreKind.performance, performance, 0.0),
            (.efficiency, efficiency, Double(performance.count) + gap),
        ]
        return groups.flatMap { kind, members, start in
            members.enumerated().map { position, index in
                CPUCoreBar(
                    id: index, kind: kind, number: position + 1,
                    fraction: min(max(fractions[index], 0), 1), slot: start + Double(position))
            }
        }
    }

    /// The width of the chart in slots: one per bar plus any group gap.
    static func slotCount(for bars: [CPUCoreBar]) -> Double {
        bars.map { $0.slot + 1 }.max() ?? 1
    }
}

/// A labelled group of the Cores tile's bars: its kind and the slots its bars span.
struct CPUCoreGroup: Equatable {
    let kind: CoreKind
    /// From the left edge of the group's first slot to the right edge of its last.
    let slots: ClosedRange<Double>

    /// The performance and efficiency groups of `bars`; none when there is only one kind.
    static func groups(of bars: [CPUCoreBar]) -> [CPUCoreGroup] {
        let groups = [CoreKind.performance, .efficiency].compactMap { kind -> CPUCoreGroup? in
            let members = bars.filter { $0.kind == kind }
            guard let first = members.map(\.slot).min(), let last = members.map(\.slot).max() else { return nil }
            return CPUCoreGroup(kind: kind, slots: first...(last + 1))
        }
        return groups.count > 1 ? groups : []
    }
}

/// The Cores tile: one bar chart, performance cores then efficiency cores, optionally with
/// each group named above its bars.
struct CPUCoresTile: View {
    /// Per-core load in kernel order; `nil` while loading or when unavailable.
    let perCore: [Double]?
    let topology: CPUTopology
    /// `.loading` shows a spinner in the chart's place; only `.unavailable` dims the bars
    /// and reads "No data".
    let loadState: LoadState
    /// Whether "Performance" and "Efficiency" name the two groups above their bars.
    var groupsByKind = false

    /// The chart's height, which the spinner keeps so the popover doesn't jump.
    private static let chartHeight: CGFloat = 40

    /// Shortest bar drawn, so an idle or unknown core still shows where it is.
    private static let minimumHeight = 0.03
    /// Space on each side of a bar, as a fraction of its slot.
    private static let barInset = 0.12

    private var isAvailable: Bool { loadState != .unavailable && perCore != nil }
    private var isGrouped: Bool { topology.efficiencyCores > 0 }

    var body: some View {
        Tile(
            title: LocalizedStringResource("Cores", bundle: .cpuFeature),
            qualifier: Self.qualifier(for: topology)
        ) {
            if loadState == .loading {
                LoadingIndicator()
                    .frame(maxWidth: .infinity, minHeight: Self.chartHeight)
            } else {
                VStack(spacing: Self.groupLabelSpacing) {
                    if groupsByKind { groupLabels }
                    chart
                }
            }
        }
    }

    private var chart: some View {
        let bars = CPUCoreBar.bars(perCore: perCore, topology: topology)
        let slotCount = CPUCoreBar.slotCount(for: bars)
        // Plain rounded rectangles, not Swift Charts: see `ChartGeometry` in GaugeUI.
        return GeometryReader { geometry in
            ForEach(bars) { bar in
                let frame = Self.frame(of: bar, slotCount: slotCount, in: geometry.size)
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .fill(color(for: bar.kind))
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .accessibilityElement()
                    .accessibilityLabel(name(of: bar))
                    .accessibilityValue(isAvailable ? Formatters.percent(bar.fraction) : noData)
            }
        }
        .frame(height: Self.chartHeight)
        .dimmedWhenUnavailable(!isAvailable)
    }

    private static let cornerRadius: CGFloat = 2
    private static let groupLabelSpacing: CGFloat = 4

    /// "Performance" and "Efficiency", each centred over its group's bars.
    @ViewBuilder private var groupLabels: some View {
        let bars = CPUCoreBar.bars(perCore: perCore, topology: topology)
        let groups = CPUCoreGroup.groups(of: bars)
        if !groups.isEmpty {
            let slotCount = CPUCoreBar.slotCount(for: bars)
            GeometryReader { geometry in
                let slotWidth = geometry.size.width / slotCount
                ForEach(groups, id: \.kind) { group in
                    groupName(group.kind)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: (group.slots.upperBound - group.slots.lowerBound) * slotWidth)
                        .position(
                            x: (group.slots.lowerBound + group.slots.upperBound) / 2 * slotWidth,
                            y: geometry.size.height / 2)
                }
            }
            .frame(height: Self.groupLabelHeight)
            .accessibilityHidden(true)
        }
    }

    private static let groupLabelHeight: CGFloat = 12

    private func groupName(_ kind: CoreKind) -> Text {
        kind == .efficiency ? Text("Efficiency", bundle: .module) : Text("Performance", bundle: .module)
    }

    /// Where `bar` is drawn in a chart of `size` that is `slotCount` slots wide: inset in
    /// its slot and standing on the bottom edge.
    static func frame(of bar: CPUCoreBar, slotCount: Double, in size: CGSize) -> CGRect {
        let slotWidth = slotCount > 0 ? size.width / slotCount : 0
        let height = max(bar.fraction, minimumHeight) * size.height
        return CGRect(
            x: (bar.slot + barInset) * slotWidth, y: size.height - height,
            width: (1 - 2 * barInset) * slotWidth, height: height)
    }

    /// "10 Performance · 4 Efficiency"; `nil` when the cores aren't grouped, since the
    /// header already gives the core count.
    static func qualifier(for topology: CPUTopology) -> String? {
        guard topology.efficiencyCores > 0 else { return nil }
        return String(
            localized: "\(topology.performanceCores) Performance · \(topology.efficiencyCores) Efficiency",
            bundle: .module)
    }

    private func color(for kind: CoreKind) -> Color {
        guard isAvailable else { return .secondary }
        return kind == .efficiency ? GaugeColor.efficiencyCores : GaugeColor.userLoad
    }

    private var noData: String { String(localized: "No data", bundle: .module) }

    /// "Performance core 2", "Efficiency core 1", or "Core 3" when the cores aren't grouped.
    private func name(of bar: CPUCoreBar) -> String {
        guard isGrouped else { return String(localized: "Core \(bar.number)", bundle: .module) }
        return bar.kind == .efficiency
            ? String(localized: "Efficiency core \(bar.number)", bundle: .module)
            : String(localized: "Performance core \(bar.number)", bundle: .module)
    }
}
