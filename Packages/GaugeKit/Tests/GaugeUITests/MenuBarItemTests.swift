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
}
