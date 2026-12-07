import GaugeCore
import SwiftUI

/// Renders any ``MenuBarItem`` in any ``MenuBarStyle``: the one menu bar renderer
/// every feature uses.
///
/// Everything draws in the menu bar's foreground colour; only the value and meters turn
/// system red when the item's ``WarningRule`` triggers. The value sits in a slot sized
/// for ``MenuBarItem/widestValueText`` so the item's width never changes as values do.
/// With no live value the text reads "—" and the graph or meter is dimmed.
public struct MenuBarLabel: View {
    private let item: MenuBarItem
    private let reading: MenuBarReading
    private let options: MenuBarOptions

    /// Creates a label showing `reading` for `item` as `options` describe.
    public init(item: MenuBarItem, reading: MenuBarReading, options: MenuBarOptions) {
        self.item = item
        self.reading = reading
        self.options = options
    }

    /// Whether `style` shows the value text: always for Symbol & Value and Label & Value,
    /// otherwise only when the user turned `showValue` on.
    public nonisolated static func showsValueText(style: MenuBarStyle, showValue: Bool) -> Bool {
        style.showsOptionalValue ? showValue : true
    }

    /// What VoiceOver reads as the value: the value text, or "No data" when unavailable
    /// (the visible "—" would be read as "em dash").
    public static func accessibilityValueText(for reading: MenuBarReading) -> String {
        reading.valueText ?? String(localized: "No data", bundle: .module)
    }

    /// Whether the item's warning rule triggers for this reading and these options.
    var isWarning: Bool {
        item.warningRule?.isTriggered(
            value: reading.warningValue, threshold: options.warningThreshold,
            enabled: options.warningEnabled) == true
    }

    private var style: MenuBarStyle { item.resolvedStyle(options.style) }
    private var color: Color { menuBarColor(isWarning: isWarning) }

    /// The label.
    public var body: some View {
        content
            .foregroundStyle(.primary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(item.title))
            .accessibilityValue(Text(verbatim: Self.accessibilityValueText(for: reading)))
    }

    @ViewBuilder private var content: some View {
        switch style {
        case .value:
            HStack(spacing: Self.spacing) {
                Image(systemName: item.symbolName).imageScale(.small)
                valueSlot(font: nil)
            }
        case .labelValue:
            VStack(alignment: .trailing, spacing: 0) {
                Text(item.caption).font(.system(size: 9, weight: .medium)).monospacedDigit()
                valueSlot(font: .system(size: 9, weight: .semibold))
            }
        case .graph, .ring, .bar:
            HStack(spacing: Self.spacing) {
                graphic.dimmedWhenUnavailable(!reading.isAvailable)
                if Self.showsValueText(style: style, showValue: options.showValue) {
                    valueSlot(font: nil)
                }
            }
        }
    }

    @ViewBuilder private var graphic: some View {
        switch style {
        case .ring:
            MeterRing(fraction: reading.fraction ?? 0, isWarning: isWarning)
        case .bar:
            MeterBar(fraction: reading.fraction ?? 0, isWarning: isWarning)
        default:
            Sparkline(values: reading.history, range: reading.historyRange)
                .tint(color)
                .frame(width: 34, height: 16)
        }
    }

    /// The value, trailing-aligned in a slot as wide as `widestValueText` in the same font.
    /// With no `font`, the slot keeps the font inherited from its parent.
    @ViewBuilder private func valueSlot(font: Font?) -> some View {
        if let font {
            valueSlot.font(font)
        } else {
            valueSlot
        }
    }

    private var valueSlot: some View {
        ZStack(alignment: .trailing) {
            Text(verbatim: item.widestValueText).hidden()
            Text(verbatim: reading.valueText ?? Self.placeholder).foregroundStyle(color)
        }
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
    }

    private static let spacing: CGFloat = 4
    private static let placeholder = "—"
}
