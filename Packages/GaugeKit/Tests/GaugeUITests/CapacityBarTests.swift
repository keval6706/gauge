import AppKit
import SwiftUI
import Testing

@testable import GaugeUI

@Suite @MainActor struct CapacityBarTests {
    @Test(arguments: [
        (0.42 as Double?, 0.42), (1.7, 1), (-0.3, 0), (Double.nan, 0), (nil, 0),
    ])
    func fillFractionIsClamped(_ fraction: Double?, _ expected: Double) {
        #expect(CapacityBar.fillFraction(fraction) == expected)
    }

    @Test func accessibilityValueIsAPercentOrNoData() {
        let locale = Locale(identifier: "en_US")
        #expect(CapacityBar.accessibilityText(0.42, locale: locale) == "42%")
        #expect(CapacityBar.accessibilityText(nil, locale: locale) == String(localized: "No data", bundle: .module))
    }

    @Test func rendersAtItsFixedHeight() {
        let view = NSHostingView(rootView: CapacityBar(fraction: 0.5, color: .blue).frame(width: 100))
        #expect(view.fittingSize.height == CapacityBar.height)
    }
}
