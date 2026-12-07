import SwiftUI

/// The top of every dropdown: feature name and context on the left, the headline value on the right.
///
/// Typography follows spec §5.1: name in `.headline`, context in `.caption` `.secondary`,
/// value in ≈26 pt light monospaced digits with the unit smaller and `.secondary`.
/// A missing value shows "—".
public struct DropdownHeader: View {
    private enum Values {
        case single(value: String?, unit: String?)
        case stacked([(symbol: String, value: String)])
    }

    private let title: LocalizedStringResource
    private let context: String?
    private let values: Values

    /// Creates a header with one headline value.
    ///
    /// - Parameters:
    ///   - title: The feature name, for example "CPU".
    ///   - context: A short line under the name, already localized, for example "Apple M4 Max · 14 cores".
    ///   - value: The formatted value without its unit, for example "38"; `nil` shows "—".
    ///   - unit: The unit drawn smaller after the value, for example "%".
    public init(title: LocalizedStringResource, context: String?, value: String?, unit: String?) {
        self.title = title
        self.context = context
        self.values = .single(value: value, unit: unit)
    }

    /// Creates a header with several values stacked on the right, such as network ↓ and ↑.
    ///
    /// - Parameters:
    ///   - title: The feature name.
    ///   - context: A short line under the name, already localized.
    ///   - values: One row per value: an SF Symbol name (for example "arrow.down") and the formatted value.
    public init(title: LocalizedStringResource, context: String?, values: [(symbol: String, value: String)]) {
        self.title = title
        self.context = context
        self.values = .stacked(values)
    }

    /// The header.
    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                if let context {
                    Text(verbatim: context).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            valueView
        }
    }

    @ViewBuilder private var valueView: some View {
        switch values {
        case .single(let value, let unit):
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(verbatim: value ?? "—").font(.system(size: 26, weight: .light))
                if value != nil, let unit {
                    Text(verbatim: unit).font(.title3.weight(.light)).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityValue(
                value.map { Text(verbatim: $0 + (unit ?? "")) } ?? Text("No data", bundle: .module))
        case .stacked(let rows):
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(rows.indices, id: \.self) { index in
                    HStack(spacing: 4) {
                        Image(systemName: rows[index].symbol).foregroundStyle(.secondary).font(.caption)
                        Text(verbatim: rows[index].value).font(.system(size: 15, weight: .light))
                    }
                    .monospacedDigit()
                }
            }
        }
    }
}
