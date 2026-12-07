import Foundation
import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The Fans item's dropdown: the fastest fan in the header, a graph with one line per fan,
/// and each fan's speed within its range.
struct SensorsFansDetailView: View {
    /// The tiles the dropdown shows, top to bottom.
    enum TileKind: Equatable {
        case history, fans
    }

    /// The tiles, top to bottom.
    static let tiles: [TileKind] = [.history, .fans]

    let model: SensorsModel

    private var fastest: FanReading? { model.displayedFastestFan }

    /// Whether the header shows a spinner: only until the first data arrives.
    var isLoading: Bool { model.loadState == .loading }

    var body: some View {
        let parts = Self.headerParts(fastest: fastest)
        DropdownContainer {
            DropdownHeader(
                title: Self.resource("Fans"), context: Self.context(fastest: fastest), value: parts?.value,
                unit: parts?.unit, isLoading: isLoading)
        } content: {
            ForEach(Self.tiles, id: \.self) { tile in
                switch tile {
                case .history:
                    historyTile
                case .fans:
                    SensorsFansTile(fans: model.fans, loadState: model.loadState)
                }
            }
        }
    }

    /// The header's context line, for example "Fastest: Fan 2"; `nil` without a fan.
    static func context(fastest: FanReading?) -> String? {
        fastest.map { String(localized: "Fastest: \(fanName($0.index))", bundle: .module) }
    }

    /// The header's value and unit, for example ("1,505", "rpm"); `nil` without a fan.
    static func headerParts(
        fastest: FanReading?, locale: Locale = .autoupdatingCurrent
    ) -> (value: String, unit: String)? {
        fastest.map { SensorFormat.rpmParts($0.rpm, locale: locale) }
    }

    /// One line per fan, in the fan colours, oldest sample first.
    static func series(_ model: SensorsModel) -> [ChartSeries] {
        model.fans.map { fan in
            ChartSeries(
                id: "fan\(fan.index)", color: color(fan.index), label: fanLabel(fan.index),
                values: model.fanSamples(index: fan.index))
        }
    }

    /// The legend value of the fan at `index`, for example "1,345": empty while loading (the
    /// dot and label stay), "—" when unavailable.
    func legendValue(for index: Int, locale: Locale = .autoupdatingCurrent) -> String {
        if model.loadState == .unavailable { return "—" }
        guard let fan = model.fans.first(where: { $0.index == index }) else {
            return model.loadState == .loading ? "" : "—"
        }
        return SensorFormat.rpmNumber(fan.rpm, locale: locale)
    }

    private var historyTile: some View {
        Tile(title: nil) {
            HistoryChart(
                series: Self.series(model), range: SensorsMonitor.fanGraphRange(model.fans), stacked: false,
                label: Self.resource("Fans history"), format: { SensorFormat.rpm($0) },
                isAvailable: model.loadState != .unavailable
            )
            .showsHistoryOnHover(of: SensorsMonitor.id)
            LegendRow(items: legendItems)
        }
    }

    private var legendItems: [LegendItem] {
        model.fans.map { fan in
            LegendItem(
                color: Self.color(fan.index), label: Self.fanLabel(fan.index), value: legendValue(for: fan.index))
        }
    }

    /// The colour of the fan at `index`, the same in the graph, the legend and the history.
    static func color(_ index: Int) -> Color { GaugeColor.fans[index % GaugeColor.fans.count] }

    /// "Fan 1" for index 0, as a resource for the legend and VoiceOver.
    static func fanLabel(_ index: Int) -> LocalizedStringResource {
        LocalizedStringResource("Fan \(index + 1)", bundle: .sensorsFeature)
    }

    private static func fanName(_ index: Int) -> String {
        String(localized: "Fan \(index + 1)", bundle: .module)
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .sensorsFeature)
    }
}
