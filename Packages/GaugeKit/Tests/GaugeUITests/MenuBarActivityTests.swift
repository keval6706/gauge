import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// An activity reading (memory paging) draws two small stacked dots instead of a value.
@Suite @MainActor struct MenuBarActivityTests {
    private func label(_ reading: MenuBarReading) -> some View {
        MenuBarLabel(
            item: .fixture(supportedStyles: [.value], reading: reading), reading: reading,
            options: MenuBarOptions(style: .value, showValue: true, warningEnabled: false, warningThreshold: 0)
        )
        .fixedSize()
    }

    private func size(_ reading: MenuBarReading) -> CGSize {
        NSHostingView(rootView: label(reading)).fittingSize
    }

    @Test func activityDrawsDotsNotText() {
        let spoken = "Paging in, not paging out"
        let dots = MenuBarReading(
            valueText: spoken, fraction: nil, warningValue: nil, activity: MenuBarActivity(top: true, bottom: false))
        let text = MenuBarReading(valueText: spoken, fraction: nil, warningValue: nil)
        #expect(size(dots).width < size(text).width / 4)
        #expect(size(dots).width >= MeterDots.diameter)
        #expect(MenuBarLabel.accessibilityValueText(for: dots) == spoken)
    }

    @Test func dotsStackTopOverBottom() {
        #expect(MeterDots.height == 2 * MeterDots.diameter + MeterDots.spacing)
    }
}
