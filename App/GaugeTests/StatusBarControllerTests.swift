import Foundation
import GaugeCore
import GaugeUI
import SwiftUI
import Testing

@testable import Gauge

/// Pins which features the status bar starts: only available ones with a shown item.
///
/// Serialized because every test shares one stable defaults suite (a UUID suite would leave a
/// new file in ~/Library/Preferences on every run). Each test clears it in `init` and `deinit`.
@MainActor
@Suite(.serialized)
final class StatusBarControllerTests {
    private let defaults: UserDefaults
    private let settings: SettingsStore

    init() {
        defaults = UserDefaults(suiteName: Self.suiteName) ?? .standard
        defaults.removePersistentDomain(forName: Self.suiteName)
        settings = SettingsStore(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.StatusBarControllerTests"

    private func controller(_ features: [any Feature]) -> StatusBarController {
        StatusBarController(features: features, settings: settings, sampler: Sampler())
    }

    @Test func unavailableFeatureIsNeverStarted() {
        let feature = RecordingFeature(isAvailable: false, defaultEnabled: true)
        controller([feature]).reload()
        #expect(feature.startCount == 0)
    }

    @Test func featureWithEveryItemHiddenIsNeverStarted() {
        let feature = RecordingFeature(isAvailable: true, defaultEnabled: false)
        controller([feature]).reload()
        #expect(feature.startCount == 0)
        #expect(feature.stopCount == 0)
    }

    @Test func shownFeatureStartsOnceAndStopsWhenHidden() {
        let feature = RecordingFeature(isAvailable: true, defaultEnabled: true)
        let controller = controller([feature])
        controller.reload()
        controller.reload()
        #expect(feature.startCount == 1)
        settings.setEnabled(false, itemID: RecordingFeature.itemID)
        controller.reload()
        #expect(feature.stopCount == 1)
    }

    /// macOS puts each new status item to the left of the existing ones, so the items are
    /// created right to left: the last item first, the first item (CPU's) last.
    @Test func createsItemsRightToLeftSoTheyReadInFeatureOrder() {
        let controller = controller([
            ItemsFeature(itemIDs: ["a1", "a2"]), ItemsFeature(itemIDs: ["b1"]),
        ])
        controller.reload()
        #expect(controller.displayedItemIDs == ["a1", "a2", "b1"])
        #expect(controller.creationLog == ["b1", "a2", "a1"])
    }

    /// Turning an item on later rebuilds every item, so it lands in its place, not at the left.
    @Test func turningAnItemOnLaterRebuildsAllItemsInOrder() {
        let controller = controller([
            ItemsFeature(itemIDs: ["a1", "a2"]), ItemsFeature(itemIDs: ["b1"]),
        ])
        settings.setEnabled(false, itemID: "a1")
        controller.reload()
        #expect(controller.creationLog == ["b1", "a2"])
        settings.setEnabled(true, itemID: "a1")
        controller.reload()
        #expect(controller.displayedItemIDs == ["a1", "a2", "b1"])
        #expect(controller.creationLog == ["b1", "a2", "b1", "a2", "a1"])
    }

    /// Items follow the order saved in Settings, across features, and still skip hidden ones.
    @Test func showsItemsInTheSavedOrder() {
        let controller = controller([
            ItemsFeature(itemIDs: ["a1", "a2"]), ItemsFeature(itemIDs: ["b1"]),
        ])
        settings.menuBarOrder = ["b1", "a2", "a1"]
        settings.setEnabled(false, itemID: "a2")
        controller.reload()
        #expect(controller.displayedItemIDs == ["b1", "a1"])
        #expect(controller.creationLog == ["a1", "b1"])
    }

    /// A new order rebuilds the items, even though the same ones are shown.
    @Test func changingTheOrderRebuildsTheItems() {
        let controller = controller([ItemsFeature(itemIDs: ["a1", "a2"])])
        controller.reload()
        settings.menuBarOrder = ["a2", "a1"]
        controller.reload()
        #expect(controller.displayedItemIDs == ["a2", "a1"])
        #expect(controller.creationLog == ["a2", "a1", "a1", "a2"])
    }

    @Test func reloadWithTheSameItemsKeepsTheStatusItems() {
        let controller = controller([ItemsFeature(itemIDs: ["a1", "a2"])])
        controller.reload()
        settings.setStyle(.ring, itemID: "a1")
        controller.reload()
        #expect(controller.creationLog == ["a2", "a1"])
    }
}

/// An available feature showing the given items, all on by default.
@MainActor
private final class ItemsFeature: Feature {
    static let id: FeatureID = "items"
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
                id: id, title: "Item", caption: "Item", symbolName: Self.symbolName, tint: .gray,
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

/// A feature that counts `start` and `stop` calls.
@MainActor
private final class RecordingFeature: Feature {
    static let id: FeatureID = "recording"
    static let displayName: LocalizedStringResource = "Recording"
    static let symbolName = "circle"
    static let itemID = "recording.item"

    let isAvailable: Bool
    private let defaultEnabled: Bool
    private(set) var startCount = 0
    private(set) var stopCount = 0

    init(isAvailable: Bool, defaultEnabled: Bool) {
        self.isAvailable = isAvailable
        self.defaultEnabled = defaultEnabled
    }

    var menuBarItems: [MenuBarItem] {
        let item = MenuBarItem(
            id: Self.itemID, title: Self.displayName, caption: Self.displayName,
            symbolName: Self.symbolName, tint: .gray, defaultEnabled: defaultEnabled,
            reading: { MenuBarReading(valueText: nil, fraction: nil, warningValue: nil) })
        return [item]
    }

    var detailView: AnyView { AnyView(EmptyView()) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) { startCount += 1 }
    func stop() { stopCount += 1 }
    func detailDidOpen() {}
    func detailDidClose() {}
}
