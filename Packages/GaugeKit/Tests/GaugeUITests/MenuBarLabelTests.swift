import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

@Suite @MainActor struct MenuBarLabelTests {
    private let rule = WarningRule(
        comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9, defaultEnabled: true)

    private func reading(_ text: String?, _ fraction: Double?) -> MenuBarReading {
        MenuBarReading(
            valueText: text, fraction: fraction, history: [0.1, 0.5], historyRange: 0...1,
            warningValue: fraction)
    }

    private func options(_ style: MenuBarStyle, showValue: Bool = false, warning: Bool = true)
        -> MenuBarOptions
    {
        MenuBarOptions(style: style, showValue: showValue, warningEnabled: warning, warningThreshold: 0.9)
    }

    private func width(_ label: MenuBarLabel) -> CGFloat {
        NSHostingView(rootView: label.fixedSize()).fittingSize.width
    }

    @Test func valueTextVisibilityPerStyle() {
        #expect(MenuBarLabel.showsValueText(style: .value, showValue: false))
        #expect(MenuBarLabel.showsValueText(style: .labelValue, showValue: false))
        #expect(!MenuBarLabel.showsValueText(style: .ring, showValue: false))
        #expect(MenuBarLabel.showsValueText(style: .ring, showValue: true))
    }

    @Test(arguments: MenuBarStyle.allCases)
    func widthStaysSteadyAsTheValueChanges(style: MenuBarStyle) {
        let item = MenuBarItem.fixture()
        let opts = options(style, showValue: true)
        let widths = [reading("5%", 0.05), reading("100%", 1), reading(nil, nil)].map {
            width(MenuBarLabel(item: item, reading: $0, options: opts))
        }
        #expect(widths.allSatisfy { $0 == widths[0] }, "\(style): \(widths)")
    }

    @Test func slotIsSizedByTheWidestValueText() {
        let r = reading("5%", 0.05)
        let narrow = width(MenuBarLabel(item: .fixture(widestValueText: "9%"), reading: r, options: options(.value)))
        let wide = width(MenuBarLabel(item: .fixture(widestValueText: "100%"), reading: r, options: options(.value)))
        #expect(wide > narrow)
    }

    @Test func hiddenValueNarrowsMeterStyles() {
        let item = MenuBarItem.fixture()
        let r = reading("5%", 0.05)
        let bare = width(MenuBarLabel(item: item, reading: r, options: options(.ring)))
        let withValue = width(MenuBarLabel(item: item, reading: r, options: options(.ring, showValue: true)))
        #expect(bare < withValue)
    }

    @Test func warnsOnlyWhenTheRuleTriggers() {
        let item = MenuBarItem.fixture(warningRule: rule)
        #expect(MenuBarLabel(item: item, reading: reading("95%", 0.95), options: options(.value)).isWarning)
        #expect(MenuBarLabel(item: item, reading: reading("90%", 0.9), options: options(.value)).isWarning)
        #expect(!MenuBarLabel(item: item, reading: reading("50%", 0.5), options: options(.value)).isWarning)
        #expect(
            !MenuBarLabel(item: item, reading: reading("95%", 0.95), options: options(.value, warning: false))
                .isWarning)
        #expect(!MenuBarLabel(item: item, reading: reading(nil, nil), options: options(.value)).isWarning)
        #expect(
            !MenuBarLabel(item: .fixture(), reading: reading("95%", 0.95), options: options(.value)).isWarning)
    }

    @Test func accessibilityValueSaysNoDataWhenUnavailable() {
        #expect(MenuBarLabel.accessibilityValueText(for: reading("38%", 0.38)) == "38%")
        #expect(MenuBarLabel.accessibilityValueText(for: reading(nil, nil)) == "No data")
    }

    @Test func liveLabelReportsEachReading() {
        var current = reading("5%", 0.05)
        var reported: [MenuBarReading] = []
        let item = MenuBarItem(
            id: "x", title: "X", caption: "X", symbolName: "cpu", tint: .blue, defaultEnabled: true,
            widestValueText: "100%", reading: { current })
        let view = NSHostingView(
            rootView: LiveMenuBarLabel(item: item, options: options(.value)) { reported.append($0) })
        view.layoutSubtreeIfNeeded()
        #expect(reported == [current])
        current = reading("7%", 0.07)
        view.rootView = LiveMenuBarLabel(item: item, options: options(.value)) { reported.append($0) }
        view.layoutSubtreeIfNeeded()
        #expect(reported.last == current)
    }

    @Test func styleNamesComeFromTheModuleCatalog() {
        #expect(
            MenuBarStyle.allCases.map { String(localized: $0.displayName) } == [
                "Symbol & Value", "Label & Value", "Graph", "Ring", "Bar",
            ])
    }
}
