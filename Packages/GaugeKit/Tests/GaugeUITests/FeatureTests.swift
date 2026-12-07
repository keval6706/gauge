import GaugeCore
import GaugeUI
import SwiftUI
import Testing

@MainActor private final class StubFeature: Feature {
    static let id: FeatureID = "stub"
    static let displayName: LocalizedStringResource = "Stub"
    static let symbolName = "questionmark"
    var isAvailable: Bool { true }
    var menuBarItems: [MenuBarItem] { [] }
    var detailView: AnyView { AnyView(EmptyView()) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}

/// A feature with one history chart and settings rows, and no per-item overrides.
@MainActor private final class ChartStubFeature: Feature {
    static let id: FeatureID = "chartStub"
    static let displayName: LocalizedStringResource = "Chart Stub"
    static let symbolName = "questionmark"
    var isAvailable: Bool { true }
    var menuBarItems: [MenuBarItem] { [] }
    var detailView: AnyView { AnyView(EmptyView()) }
    var settingsView: AnyView? { AnyView(EmptyView()) }
    var historyCharts: [HistoryChartSpec] {
        let line = HistoryLine(seriesKey: "chartStub.only", label: "Line", color: .blue)
        return [HistoryChartSpec(id: "only", title: "Only", layout: .lines([line]), scale: .peak(floor: 1)) { "\($0)" }]
    }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}

@Suite @MainActor struct FeatureTests {
    @Test func featureIDIsTheTypeIDFromAnExistential() {
        let feature: any Feature = StubFeature()
        #expect(feature.featureID == "stub")
    }

    @Test func menuItemsDefaultToNone() {
        let feature: any Feature = StubFeature()
        #expect(feature.menuItems.isEmpty)
    }

    @Test func historyChartsDefaultToNone() {
        let feature: any Feature = StubFeature()
        #expect(feature.historyCharts.isEmpty)
    }

    /// A feature that doesn't tell its items apart gives every item its own dropdown,
    /// history charts and settings rows.
    @Test func perItemDropdownDefaultsToTheFeaturesOwn() {
        let feature: any Feature = ChartStubFeature()
        #expect(feature.historyCharts(for: "anyItem").map(\.id) == ["only"])
        #expect(feature.settingsView(for: "anyItem") != nil)
        let plain: any Feature = StubFeature()
        #expect(plain.historyCharts(for: "anyItem").isEmpty)
        #expect(plain.settingsView(for: "anyItem") == nil)
        _ = plain.detailView(for: "anyItem")
    }
}
