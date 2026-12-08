import Foundation
import GaugeCore
import GaugeUI
import HistoryKit
import SwiftUI
import Testing

@testable import Gauge

/// Pins how Settings reorders the menu bar: the list it shows, what a move saves, and the
/// menu bar following it.
///
/// Serialized because every test shares one stable defaults suite (a UUID suite would leave a
/// new file in ~/Library/Preferences on every run). Each test clears it in `init` and `deinit`.
@MainActor
@Suite(.serialized)
final class MenuBarOrderSettingsTests {
    private let defaults: UserDefaults
    private let settings: SettingsStore
    private var controller: StatusBarController?

    init() throws {
        defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
        settings = SettingsStore(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.MenuBarOrderSettingsTests"

    private func makeModel(_ features: [any Feature]? = nil) -> SettingsModel {
        let sampler = Sampler()
        let features =
            features ?? [
                OrderItemsFeature(itemIDs: ["cpu", "memory"]), OrderItemsFeature(itemIDs: ["network"]),
            ]
        let controller = StatusBarController(features: features, settings: settings, sampler: sampler)
        self.controller = controller
        return SettingsModel(
            features: features, settings: settings, sampler: sampler, controller: controller,
            historyRecorder: HistoryRecorder(sources: [], isEnabled: false) { nil })
    }

    @Test func listsItemsInFeatureOrderUntilMoved() {
        #expect(makeModel().entries.map(\.id) == ["cpu", "memory", "network"])
    }

    @Test func listsItemsInTheSavedOrder() {
        settings.menuBarOrder = ["network", "cpu"]
        #expect(makeModel().entries.map(\.id) == ["network", "cpu", "memory"])
    }

    @Test func movingAnItemSavesTheOrderAndUpdatesTheMenuBar() throws {
        let model = makeModel()
        model.moveItem("network", onto: "cpu")
        #expect(model.entries.map(\.id) == ["network", "cpu", "memory"])
        #expect(settings.menuBarOrder == ["network", "cpu", "memory"])
        #expect(try #require(controller).displayedItemIDs == ["network", "cpu", "memory"])
    }

    /// Hidden items keep their place in the list, so turning one on shows it where it was put.
    @Test func hiddenItemsKeepTheirPlace() throws {
        let model = makeModel()
        model.setEnabled(false, try #require(model.entry(id: "memory")).item)
        model.moveItem("memory", onto: "network")
        #expect(model.entries.map(\.id) == ["cpu", "network", "memory"])
        #expect(try #require(controller).displayedItemIDs == ["cpu", "network"])
    }

    @Test func movingAnItemToAnIndexSavesTheOrder() throws {
        let model = makeModel()
        model.moveItem("cpu", to: 2)
        #expect(model.entries.map(\.id) == ["memory", "network", "cpu"])
        #expect(settings.menuBarOrder == ["memory", "network", "cpu"])
        #expect(try #require(controller).displayedItemIDs == ["memory", "network", "cpu"])
    }

    @Test func movingAnUnknownItemChangesNothing() {
        let model = makeModel()
        model.moveItem("battery", onto: "cpu")
        #expect(model.entries.map(\.id) == ["cpu", "memory", "network"])
        #expect(settings.menuBarOrder.isEmpty)
    }

    /// A device item that appears later joins the list at the end; the others keep their order.
    @Test func refreshEntriesPicksUpNewItems() {
        let feature = OrderItemsFeature(itemIDs: ["cpu", "memory"])
        let model = makeModel([feature, OrderItemsFeature(itemIDs: ["network"])])
        model.moveItem("network", to: 0)
        feature.itemIDs.append("headset")
        model.refreshEntries()
        #expect(model.entries.map(\.id) == ["network", "cpu", "memory", "headset"])
        #expect(model.isEnabled(feature.menuBarItems[2]))
    }

    /// A feature whose items have no page of their own gets one page in the sidebar.
    @Test func featurePageListedWhenNoItemHasAPage() {
        let pageless = OrderItemsFeature(itemIDs: ["device"], hasSettingsPage: false)
        let model = makeModel([OrderItemsFeature(itemIDs: ["cpu"]), pageless])
        #expect(model.featurePages.map(\.page.symbolName) == ["headphones"])
    }
}

/// An available feature showing the given items, all on by default.
@MainActor
private final class OrderItemsFeature: Feature {
    static let id: FeatureID = "orderItems"
    static let displayName: LocalizedStringResource = "Items"
    static let symbolName = "circle"

    let isAvailable = true
    var itemIDs: [String]
    private let hasSettingsPage: Bool

    init(itemIDs: [String], hasSettingsPage: Bool = true) {
        self.itemIDs = itemIDs
        self.hasSettingsPage = hasSettingsPage
    }

    var menuBarItems: [MenuBarItem] {
        itemIDs.map { id in
            MenuBarItem(
                id: id, title: "Item", caption: "Item", symbolName: "circle", tint: .gray,
                defaultEnabled: true, hasSettingsPage: hasSettingsPage,
                reading: { MenuBarReading(valueText: nil, fraction: nil, warningValue: nil) })
        }
    }

    var settingsPage: FeatureSettingsPage? {
        hasSettingsPage
            ? nil
            : FeatureSettingsPage(
                title: "Devices", symbolName: "headphones", tint: .blue, summary: "",
                content: AnyView(EmptyView()))
    }

    var detailView: AnyView { AnyView(EmptyView()) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}
