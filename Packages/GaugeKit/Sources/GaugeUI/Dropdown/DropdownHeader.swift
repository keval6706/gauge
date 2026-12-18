import SwiftUI

/// The top of every dropdown: feature name and context on the left, the headline value on the right.
///
/// Typography follows spec §5.1: name in `.headline`, context in `.caption` `.secondary`,
/// value in ≈26 pt light monospaced digits with the unit smaller and `.secondary`.
/// A missing value shows "—" (read as "No data"), or a small spinner while ``isLoading``.
/// VoiceOver reads the name once, as a heading. While monitoring is paused
/// (`\.isMonitoringPaused`) the context line ends with "Paused".
public struct DropdownHeader: View {
    /// One of several values stacked on the right of the header, such as the network download rate.
    public struct StackedValue: Sendable {
        /// The SF Symbol drawn before the value, for example "arrow.down".
        public let symbol: String
        /// What VoiceOver calls the value, for example "Download".
        public let label: LocalizedStringResource
        /// The formatted value, for example "4.2 MB/s".
        public let value: String

        /// Creates a stacked value.
        public init(symbol: String, label: LocalizedStringResource, value: String) {
            self.symbol = symbol
            self.label = label
            self.value = value
        }
    }

    private enum Values {
        case single(value: String?, unit: String?, isLoading: Bool)
        case stacked([StackedValue])
    }

    private let title: LocalizedStringResource
    private let context: String?
    private let values: Values
    @Environment(\.isMonitoringPaused) private var isPaused

    /// The context line to show: `context`, followed by "Paused" while monitoring is paused.
    static func contextText(_ context: String?, isPaused: Bool) -> String? {
        guard isPaused else { return context }
        let paused = String(localized: "Paused", bundle: .module)
        guard let context else { return paused }
        return String(localized: "\(context) · \(paused)", bundle: .module)
    }

    /// Creates a header with one headline value.
    ///
    /// - Parameters:
    ///   - title: The feature name, for example "CPU".
    ///   - context: A short line under the name, already localized, for example "Apple M4 Max · 14 cores".
    ///   - value: The formatted value without its unit, for example "38"; `nil` shows "—".
    ///   - unit: The unit drawn smaller after the value, for example "%".
    ///   - isLoading: `true` while no data has arrived yet and nothing has failed: a `nil` value then
    ///     shows a spinner instead of "—". Ignored when `value` is non-nil. Defaults to `false`.
    public init(
        title: LocalizedStringResource, context: String?, value: String?, unit: String?, isLoading: Bool = false
    ) {
        self.title = title
        self.context = context
        self.values = .single(value: value, unit: unit, isLoading: isLoading)
    }

    /// Creates a header with several values stacked on the right, such as network ↓ and ↑.
    ///
    /// - Parameters:
    ///   - title: The feature name.
    ///   - context: A short line under the name, already localized.
    ///   - values: The values, top to bottom.
    public init(title: LocalizedStringResource, context: String?, values: [StackedValue]) {
        self.title = title
        self.context = context
        self.values = .stacked(values)
    }

    /// The header.
    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                if let context = Self.contextText(context, isPaused: isPaused) {
                    Text(verbatim: context).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            valueView
        }
        .preference(key: DropdownHeadlineKey.self, value: headline)
    }

    /// The headline reading the Combined dropdown shows beside the module's name.
    var headline: DropdownHeadline? {
        switch values {
        case .single(let value, let unit, _): DropdownHeadline.single(value: value, unit: unit)
        case .stacked(let rows): DropdownHeadline.stacked(rows)
        }
    }

    @ViewBuilder private var valueView: some View {
        switch values {
        case .single(let value, let unit, let isLoading):
            if value == nil, isLoading {
                // As tall as the 26 pt value, so the header doesn't grow when the value arrives.
                LoadingIndicator().frame(height: 32)
            } else {
                singleValue(value, unit: unit)
            }
        case .stacked(let rows):
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(rows.indices, id: \.self) { index in
                    stackedRow(rows[index])
                }
            }
        }
    }

    private func singleValue(_ value: String?, unit: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(verbatim: value ?? "—").font(.system(size: 26, weight: .light))
            if value != nil, let unit {
                Text(verbatim: unit).font(.title3.weight(.light)).foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            value.map { Text(verbatim: $0 + (unit ?? "")) } ?? Text("No data", bundle: .module))
    }

    private func stackedRow(_ row: StackedValue) -> some View {
        HStack(spacing: 4) {
            Image(systemName: row.symbol).foregroundStyle(.secondary).font(.caption)
            Text(verbatim: row.value).font(.system(size: 15, weight: .light))
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(row.label))
        .accessibilityValue(Text(verbatim: row.value))
    }
}
