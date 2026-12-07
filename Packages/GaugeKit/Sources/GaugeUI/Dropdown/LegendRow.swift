import SwiftUI

/// One entry in a ``LegendRow``: a coloured dot, a label and the live value.
public struct LegendItem: Sendable {
    /// The series colour; use a ``GaugeColor`` member.
    public let color: Color
    /// The series name, for example "User".
    public let label: LocalizedStringResource
    /// The formatted live value, for example "27%".
    public let value: String

    /// Creates a legend entry.
    public init(color: Color, label: LocalizedStringResource, value: String) {
        self.color = color
        self.label = label
        self.value = value
    }
}

/// The legend under a graph: coloured dots with live values, in caption type.
public struct LegendRow: View {
    private let items: [LegendItem]

    /// Creates a legend from `items`, shown leading to trailing in order.
    public init(items: [LegendItem]) {
        self.items = items
    }

    /// The legend.
    public var body: some View {
        HStack(spacing: 12) {
            ForEach(items.indices, id: \.self) { index in
                entry(items[index])
            }
            Spacer(minLength: 0)
        }
        .font(.caption)
    }

    private func entry(_ item: LegendItem) -> some View {
        HStack(spacing: 4) {
            Circle().fill(item.color).frame(width: 7, height: 7)
            Text(item.label)
            Text(verbatim: item.value).monospacedDigit().foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
