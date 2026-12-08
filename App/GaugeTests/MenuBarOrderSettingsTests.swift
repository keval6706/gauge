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

    private func makeModel() -> SettingsModel {
        let sampler = Sampler()
        let features: [any Feature] = [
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
}

/// An available feature showing the given items, all on by default.
@MainActor
private final class OrderItemsFeature: Feature {
    static let id: FeatureID = "orderItems"
    static let displayName: LocalizedStringResource = "Items"
    static let symbolName = "circle"

    let isAvailable = true
    private let itemIDs: [String]

    init(itemIDs: [String]) {
        self.itemIDs = itemIDs
    }

    var menuBarItems: [MenuBarItem] {
        itemIDs.map { id in
            MenuBarItem(
                id: id, title: "Item", caption: "Item", symbolName: "circle", tint: .gray,
                defaultEnabled: true,
                reading: { MenuBarReading(valueText: nil, fraction: nil, warningValue: nil) })
        }
    }

    var detailView: AnyView { AnyView(EmptyView()) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}
