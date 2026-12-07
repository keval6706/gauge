import GaugeCore
import SwiftUI

/// One plotted series in a history chart.
public struct HistoryLine: Sendable {
    /// The stored series key, fully qualified with the item, such as "network.upload".
    public let seriesKey: String
    /// The series name shown in the legend, hover annotation and summaries.
    public let label: LocalizedStringResource
    /// The series colour; use a ``GaugeColor`` member.
    public let color: Color

    /// Creates a series.
    public init(seriesKey: String, label: LocalizedStringResource, color: Color) {
        self.seriesKey = seriesKey
        self.label = label
        self.color = color
    }
}

/// How a history chart picks its value axis.
public enum HistoryScale: Sendable, Equatable {
    /// Always this range, such as `0...1` for a fraction. With a mirrored layout it must be
    /// symmetric around zero.
    case fixed(ClosedRange<Double>)
    /// From zero to the largest bucket maximum, never less than `floor`.
    case peak(floor: Double)
    /// Symmetric around zero, reaching the largest magnitude, never less than `floor`.
    case signedPeak(floor: Double)
}

/// What one chart in the history window draws (spec §5.9).
public struct HistoryChartSpec: Identifiable, Sendable {
    /// How the series share the chart.
    public enum Layout: Sendable {
        /// Overlaid lines on one axis.
        case lines([HistoryLine])
        /// `up` above a zero line and `down` mirrored below it, on one shared scale.
        case mirrored(up: HistoryLine, down: HistoryLine)  // swiftlint:disable:this identifier_name
    }

    /// Stable identifier, unique within one window.
    public let id: String
    /// The section title, such as "Network".
    public let title: LocalizedStringResource
    /// How the series share the chart.
    public let layout: Layout
    /// How the value axis is chosen. A `.fixed` range used with `.mirrored` must be symmetric
    /// around zero (such as `-1...1`), because the lower half plots negated values.
    public let scale: HistoryScale
    /// Formats a raw value for the axis, legend, annotation and VoiceOver.
    public let format: @Sendable (Double) -> String

    /// Every series in drawing order.
    public var lines: [HistoryLine] {
        switch layout {
        case .lines(let lines): lines
        case .mirrored(let upper, let lower): [upper, lower]
        }
    }

    /// The stored keys of ``lines``.
    public var seriesKeys: [String] { lines.map(\.seriesKey) }

    /// Creates a chart description.
    public init(
        id: String, title: LocalizedStringResource, layout: Layout, scale: HistoryScale,
        format: @escaping @Sendable (Double) -> String
    ) {
        self.id = id
        self.title = title
        self.layout = layout
        self.scale = scale
        self.format = format
    }
}

/// Fetches the buckets of `seriesKeys` for a range. GaugeUI never touches the store itself.
public typealias HistoryLoader = @Sendable ([String], HistoryRange) async -> HistoryLoadResult

/// What a ``HistoryLoader`` found.
public enum HistoryLoadResult: Sendable {
    /// Buckets per series key, oldest first; missing keys have no history.
    case points([String: [HistoryPoint]])
    /// The user turned history off.
    case off
    /// History is on but the store can't be read.
    case unavailable
}
