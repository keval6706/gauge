import Foundation
import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The Load Average tile: the 1, 5 and 15 minute load averages as three lines, their
/// latest values, and how long the Mac has been up.
struct CPULoadTile: View {
    /// The latest load averages; `nil` shows "—" (or nothing while loading).
    let loadAverage: LoadAverage?
    /// Recent load averages, oldest first.
    let history: [LoadAverage]
    /// The chip's core count: the graph's scale reaches at least this far.
    let coreCount: Int
    /// When the Mac last started; `nil` shows "—".
    let bootTime: Date?
    let loadState: LoadState
    @Environment(\.dropdownPalette) private var palette

    /// The tile's qualifier, naming the three averages in order.
    static var qualifier: String { String(localized: "1 · 5 · 15 min", bundle: .module) }

    /// `seconds` of uptime in days, hours and minutes, for example "6 days, 4 hr, 12 min".
    static func uptimeText(_ seconds: TimeInterval, locale: Locale = .autoupdatingCurrent) -> String {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = locale
        formatter.calendar = calendar
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .short
        formatter.zeroFormattingBehavior = .dropAll
        return formatter.string(from: max(seconds, 0).rounded(.down)) ?? ""
    }

    var body: some View {
        Tile(title: LocalizedStringResource("Load Average", bundle: .cpuFeature), qualifier: Self.qualifier) {
            HistoryChart(
                series: series, range: 0...scaleTop, stacked: false,
                label: LocalizedStringResource("Load average history", bundle: .cpuFeature),
                format: { CPUMonitor.formatLoad($0) }, isAvailable: loadAverage != nil)
            LegendRow(items: [
                legend(0, "1 min", loadAverage?.oneMinute),
                legend(1, "5 min", loadAverage?.fiveMinutes),
                legend(2, "15 min", loadAverage?.fifteenMinutes),
            ])
            TimelineView(.periodic(from: .now, by: 60)) { context in
                ValueRow(
                    label: LocalizedStringResource("Uptime", bundle: .cpuFeature),
                    value: bootTime.map { Self.uptimeText(context.date.timeIntervalSince($0)) })
            }
        }
    }

    private var series: [ChartSeries] {
        [
            ChartSeries(
                id: "1", color: palette.color(CPUDropdown.loadAverages[0]), label: resource("1 min"),
                values: history.map(\.oneMinute)),
            ChartSeries(
                id: "5", color: palette.color(CPUDropdown.loadAverages[1]), label: resource("5 min"),
                values: history.map(\.fiveMinutes)),
            ChartSeries(
                id: "15", color: palette.color(CPUDropdown.loadAverages[2]), label: resource("15 min"),
                values: history.map(\.fifteenMinutes)),
        ]
    }

    private var scaleTop: Double {
        let all = history.flatMap { [$0.oneMinute, $0.fiveMinutes, $0.fifteenMinutes] }
        return CPUMonitor.loadScaleTop(coreCount: coreCount, history: all)
    }

    private func legend(_ index: Int, _ label: String.LocalizationValue, _ value: Double?) -> LegendItem {
        let text = value.map { CPUMonitor.formatLoad($0) } ?? (loadState == .loading ? "" : "—")
        return LegendItem(color: palette.color(CPUDropdown.loadAverages[index]), label: resource(label), value: text)
    }

    private func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .cpuFeature)
    }
}
