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
}
