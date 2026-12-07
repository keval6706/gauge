import GaugeCore
import GaugeUI
import SwiftUI

extension MenuBarItem {
    /// An item with test defaults; override only what a test cares about.
    @MainActor static func fixture(
        id: String = "x",
        supportedStyles: [MenuBarStyle] = MenuBarStyle.allCases,
        widestValueText: String = "100%",
        warningRule: WarningRule? = nil,
        reading: MenuBarReading = MenuBarReading(
            valueText: "5%", fraction: 0.05, history: [], historyRange: 0...1, warningValue: 0.05)
    ) -> MenuBarItem {
        MenuBarItem(
            id: id, title: "X", caption: "X", symbolName: "cpu", tint: .blue, defaultEnabled: true,
            supportedStyles: supportedStyles, widestValueText: widestValueText,
            warningRule: warningRule, reading: { reading })
    }
}
