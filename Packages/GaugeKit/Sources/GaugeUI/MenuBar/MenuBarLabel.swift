import GaugeCore
import SwiftUI

/// Renders any ``MenuBarItem`` in any ``MenuBarStyle``: the one menu bar renderer
/// every feature uses.
///
/// Everything draws in the menu bar's foreground colour; only the value and meters turn
/// system red when the item's ``WarningRule`` triggers. The value sits in a slot sized
/// for ``MenuBarItem/widestValueText`` so the item's width never changes as values do.
/// With no live value the text reads "—" and the graph or meter is dimmed.
///
/// A reading with a ``MenuBarReading/pair`` (network ↓/↑, disk read/write) draws two
/// 9 pt lines, `[symbol] value`, in Symbol & Value and Label & Value, with no item symbol
/// or caption, and two bars in the Bar style. Ring and Graph use the reading's own
/// `fraction` and `history`.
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
    /// (the visible "—" would be read as "em dash"). A pair reads both halves, for example
    /// "Download 1.2 MB/s, Upload 80 kB/s".
    public static func accessibilityValueText(for reading: MenuBarReading) -> String {
        guard let pair = reading.pair else { return spokenValue(reading.valueText) }
        let topLabel = String(localized: pair.top.label)
        let topValue = spokenValue(pair.top.valueText)
        let bottomLabel = String(localized: pair.bottom.label)
        let bottomValue = spokenValue(pair.bottom.valueText)
        return String(localized: "\(topLabel) \(topValue), \(bottomLabel) \(bottomValue)", bundle: .module)
    }

    private static func spokenValue(_ text: String?) -> String {
        text ?? String(localized: "No data", bundle: .module)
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
        if let pair = reading.pair, style != .ring, style != .graph {
            pairContent(pair)
        } else {
            singleContent
        }
    }

    @ViewBuilder private var singleContent: some View {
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

    /// Two stacked lines in the value styles, or two bars (plus the optional value) in Bar.
    @ViewBuilder private func pairContent(_ pair: MenuBarPair) -> some View {
        if style == .bar {
            HStack(spacing: Self.spacing) {
                HStack(spacing: Self.pairBarSpacing) {
                    MeterBar(fraction: pair.top.fraction ?? 0, isWarning: isWarning)
                    MeterBar(fraction: pair.bottom.fraction ?? 0, isWarning: isWarning)
                }
                .dimmedWhenUnavailable(!reading.isAvailable)
                if Self.showsValueText(style: style, showValue: options.showValue) {
                    valueSlot(font: nil)
                }
            }
        } else {
            VStack(alignment: .trailing, spacing: 0) {
                pairLine(pair.top)
                pairLine(pair.bottom)
            }
            .font(.system(size: Self.pairFontSize, weight: .semibold))
        }
    }

    private func pairLine(_ half: MenuBarPair.Half) -> some View {
        HStack(spacing: Self.pairSymbolSpacing) {
            Image(systemName: half.symbol)
            valueSlot(text: half.valueText)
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

    private var valueSlot: some View { valueSlot(text: reading.valueText) }

    private func valueSlot(text: String?) -> some View {
        ZStack(alignment: .trailing) {
            Text(verbatim: item.widestValueText).hidden()
            Text(verbatim: text ?? Self.placeholder).foregroundStyle(color)
        }
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
    }

    private static let spacing: CGFloat = 4
    private static let pairFontSize: CGFloat = 9
    private static let pairSymbolSpacing: CGFloat = 2
    private static let pairBarSpacing: CGFloat = 2
    private static let placeholder = "—"
}
