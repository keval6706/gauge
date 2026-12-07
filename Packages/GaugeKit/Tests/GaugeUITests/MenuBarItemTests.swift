import Foundation
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

@Suite @MainActor struct MenuBarItemTests {
    @Test func resolvedStyleFallsBackToFirstSupported() {
        let item = MenuBarItem(
            id: "x", title: "X", defaultEnabled: true, supportedStyles: [.value, .ring]
        ) { _ in AnyView(EmptyView()) }
        #expect(item.resolvedStyle(.ring) == .ring)
        #expect(item.resolvedStyle(.graph) == .value)
        #expect(item.resolvedStyle(nil) == .value)
    }

    @Test func emptySupportedStylesDefaultsToValue() {
        let item = MenuBarItem(
            id: "x", title: "X", defaultEnabled: true, supportedStyles: []
        ) { _ in AnyView(EmptyView()) }
        #expect(item.supportedStyles == [.value])
    }

    @Test func meterFractionClampsAndRejectsNonFinite() {
        #expect(MeterRing.clamped(1.5) == 1)
        #expect(MeterRing.clamped(-1) == 0)
        #expect(MeterRing.clamped(.nan) == 0)
        #expect(MeterRing.clamped(.infinity) == 0)
        #expect(MeterBar.clamped(0.25) == 0.25)
    }

    @Test func storedStyleReadsSettingsAndFallsBackToDefault() throws {
        let suite = "MenuBarItemTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        let item = MenuBarItem(
            id: "x", title: "X", defaultEnabled: true, supportedStyles: [.graph, .ring]
        ) { _ in AnyView(EmptyView()) }

        #expect(item.storedStyle(in: settings) == .graph)
        settings.setStyle(.ring, itemID: "x")
        #expect(item.storedStyle(in: settings) == .ring)
        settings.setStyle(.bar, itemID: "x")
        #expect(item.storedStyle(in: settings) == .graph)
    }
}
