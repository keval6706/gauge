import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// Symbol & Value can draw the symbol alone (a VPN lock) or the text alone (a country flag).
@Suite @MainActor struct MenuBarValueLayoutTests {
    private func width(_ reading: MenuBarReading) -> CGFloat {
        let label = MenuBarLabel(
            item: .fixture(supportedStyles: [.value], reading: reading), reading: reading,
            options: MenuBarOptions(style: .value, showValue: true, warningEnabled: false, warningThreshold: 0)
        )
        .fixedSize()
        return NSHostingView(rootView: label).fittingSize.width
    }

    private let spoken = "VPN connected, tunnel interface utun3"

    @Test func symbolOnlyDrawsNoText() {
        let both = MenuBarReading(valueText: spoken, fraction: nil, warningValue: nil)
        let symbol = MenuBarReading(valueText: spoken, fraction: nil, warningValue: nil, valueLayout: .symbolOnly)
        #expect(width(symbol) < width(both) / 4)
        #expect(width(symbol) > 0)
        #expect(MenuBarLabel.accessibilityValueText(for: symbol) == spoken)
    }

    @Test func textOnlyDrawsNoSymbol() {
        let both = MenuBarReading(valueText: "AB", fraction: nil, warningValue: nil)
        let text = MenuBarReading(valueText: "AB", fraction: nil, warningValue: nil, valueLayout: .textOnly)
        #expect(width(text) < width(both))
    }

    @Test func spokenValueReplacesTheShownText() {
        let flag = MenuBarReading(
            valueText: "🇳🇿", fraction: nil, warningValue: nil, valueLayout: .textOnly, spokenValue: "New Zealand")
        #expect(MenuBarLabel.accessibilityValueText(for: flag) == "New Zealand")
    }

    @Test func defaultsKeepSymbolAndTextUndimmed() {
        let reading = MenuBarReading(valueText: "1", fraction: nil, warningValue: nil)
        #expect(reading.valueLayout == .symbolAndText)
        #expect(!reading.isDimmed)
        #expect(reading.spokenValue == nil)
    }
}
