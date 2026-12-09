import Foundation
import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The Fans item's dropdown: the fastest fan in the header, a graph with one line per fan,
/// and each fan's speed within its range.
struct SensorsFansDetailView: View {
    /// The tiles the dropdown shows, top to bottom.
    enum TileKind: String, Equatable {
        case history = "fansGraph"
        case fans, apps
    }

    /// The tiles, top to bottom, by default and with no apps.
    static let tiles: [TileKind] = [.history, .fans]

    /// The tiles to show, in the shown sections' `order`; the apps row only when `hasApps`.
    static func visibleTiles(hasApps: Bool, order: [String]) -> [TileKind] {
        order.compactMap(TileKind.init(rawValue:)).filter { $0 != .apps || hasApps }
    }

    /// Room above the highest recent speed, as a share of it.
    static let graphHeadroom = 0.15

    let model: SensorsModel
    /// The user's section order, colours and apps row; nil for the defaults and no apps.
    var customization: DropdownCustomization?

    private var fastest: FanReading? { model.displayedFastestFan }

    /// Whether the header shows a spinner: only until the first data arrives.
    var isLoading: Bool { model.loadState == .loading }

    @Environment(\.isDropdownSummary) private var isSummary

    var body: some View {
        let parts = Self.headerParts(fastest: fastest)
        DropdownContainer {
            DropdownHeader(
                title: Self.resource("Fans"), context: Self.context(fastest: fastest), value: parts?.value,
                unit: parts?.unit, isLoading: isLoading)
        } content: {
            ForEach(
                DropdownSummary.tiles(
                    Self.visibleTiles(
                        hasApps: !(customization?.apps.isEmpty ?? true),
                        order: customization?.visibleSectionIDs ?? SensorsDropdown.sections.map(\.id)),
                    isSummary: isSummary),
                id: \.self
            ) { tile in
                switch tile {
                case .history:
                    historyTile
                case .fans:
                    SensorsFansTile(fans: model.fans, loadState: model.loadState)
                case .apps:
                    DropdownAppsTile(bundleIDs: customization?.apps ?? [])
                }
            }
        }
        .environment(\.dropdownPalette, customization?.palette ?? DropdownPalette())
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

    /// The graph's scale: from 0 to the highest recent speed of any fan plus
    /// ``graphHeadroom``, never below ``SensorsMonitor/fanScaleFloor``, so normal changes
    /// around idle speeds show. Non-finite samples are ignored.
    static func graphRange(series: [[Double]]) -> ClosedRange<Double> {
        let peak = series.joined().filter(\.isFinite).max() ?? 0
        return 0...max(SensorsMonitor.fanScaleFloor, peak * (1 + graphHeadroom))
    }

    /// The legend value of the fan at `index`, for example "1,345": empty while loading (the
    /// dot and label stay), "—" when unavailable.
    func legendValue(for index: Int, locale: Locale = .autoupdatingCurrent) -> String {
        if model.loadState == .unavailable { return SensorFormat.placeholder }
        guard let fan = model.fans.first(where: { $0.index == index }) else {
            return model.loadState == .loading ? "" : SensorFormat.placeholder
        }
        return SensorFormat.rpmNumber(fan.rpm, locale: locale)
    }

    private var historyTile: some View {
        let series = Self.series(model)
        return Tile(title: nil) {
            HistoryChart(
                series: series, range: Self.graphRange(series: series.map(\.values)), stacked: false,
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
