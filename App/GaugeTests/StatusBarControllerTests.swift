import Foundation
import GaugeCore
import GaugeUI
import SwiftUI
import Testing

@testable import Gauge

/// Pins which features the status bar starts: only available ones with a shown item.
@MainActor
struct StatusBarControllerTests {
    private let defaults: UserDefaults
    private let settings: SettingsStore

    init() {
        let suite = "StatusBarControllerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        settings = SettingsStore(defaults: defaults)
    }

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
            widestValueText: "100%",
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
