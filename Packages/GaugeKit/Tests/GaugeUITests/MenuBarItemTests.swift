import Foundation
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

@Suite @MainActor struct MenuBarItemTests {
    @Test func itemsOfferAllStylesByDefault() {
        let item = MenuBarItem.fixture()
        #expect(item.supportedStyles == MenuBarStyle.allCases)
        #expect(item.resolvedStyle(nil) == .value)
    }

    @Test func resolvedStyleFallsBackToFirstSupported() {
        let item = MenuBarItem.fixture(supportedStyles: [.value, .ring])
        #expect(item.resolvedStyle(.ring) == .ring)
        #expect(item.resolvedStyle(.graph) == .value)
        #expect(item.resolvedStyle(nil) == .value)
    }

    @Test func emptySupportedStylesDefaultsToValue() {
        #expect(MenuBarItem.fixture(supportedStyles: []).supportedStyles == [.value])
    }

    @Test func meterFractionClampsAndRejectsNonFinite() {
        #expect(MeterRing.clamped(1.5) == 1)
        #expect(MeterRing.clamped(-1) == 0)
        #expect(MeterRing.clamped(.nan) == 0)
        #expect(MeterRing.clamped(.infinity) == 0)
        #expect(MeterBar.clamped(0.25) == 0.25)
    }

    @Test func optionsComeFromSettingsWithItemDefaults() throws {
        let suite = "MenuBarItemTests.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        let s = SettingsStore(defaults: d)
        let item = MenuBarItem.fixture(
            warningRule: WarningRule(
                comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: true))
        let o = item.options(in: s)
        #expect(o == MenuBarOptions(style: .value, showValue: false, warningEnabled: true, warningThreshold: 0.9))
        d.set("bogus", forKey: "item.\(item.id).style")
        #expect(item.options(in: s).style == .value)
    }

    @Test func optionsReflectStoredValues() throws {
        let suite = "MenuBarItemTests.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        let s = SettingsStore(defaults: d)
        let item = MenuBarItem.fixture(
            supportedStyles: [.graph, .ring],
            warningRule: WarningRule(
                comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: false))
        #expect(item.options(in: s).style == .graph)
        s.setStyle(.ring, itemID: "x")
        s.setShowValue(true, itemID: "x")
        s.setWarningEnabled(true, itemID: "x")
        s.setWarningThreshold(0.7, itemID: "x")
        #expect(
            item.options(in: s)
                == MenuBarOptions(style: .ring, showValue: true, warningEnabled: true, warningThreshold: 0.7))
        s.setStyle(.bar, itemID: "x")
        #expect(item.options(in: s).style == .graph)
    }

    @Test func itemsWithoutAWarningRuleNeverWarn() throws {
        let suite = "MenuBarItemTests.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        let s = SettingsStore(defaults: d)
        s.setWarningEnabled(true, itemID: "x")
        #expect(!MenuBarItem.fixture().options(in: s).warningEnabled)
    }
}
