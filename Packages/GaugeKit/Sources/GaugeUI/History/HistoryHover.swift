import GaugeCore
import SwiftUI

/// The buckets under the pointer: each series' nearest bucket within the gap threshold.
struct HistoryHover {
    struct Entry {
        let line: HistoryLine
        let point: HistoryPoint
        let text: String
    }

    /// Where the rule is drawn: the hovered bucket closest to the pointer.
    let date: Date
    let entries: [Entry]

    /// `nil` when no series has a bucket close enough to `time`.
    init?(spec: HistoryChartSpec, range: HistoryRange, points: [String: [HistoryPoint]], time: Int64) {
        let entries = spec.lines.compactMap { line -> Entry? in
            let buckets = (points[line.seriesKey] ?? []).filter { $0.average.isFinite }
            guard let point = HistoryChartMath.nearest(buckets, to: time, within: range.gapThreshold) else {
                return nil
            }
            return Entry(line: line, point: point, text: Self.text(point, format: spec.format, range: range))
        }
        guard let closest = entries.min(by: { abs($0.point.time - time) < abs($1.point.time - time) }) else {
            return nil
        }
        self.date = closest.point.date
        self.entries = entries
    }

    /// The average, plus "min–max" for buckets coarser than 2 s.
    private static func text(
        _ point: HistoryPoint, format: (Double) -> String, range: HistoryRange
    ) -> String {
        let average = format(point.average)
        guard range.resolution > 2 else { return average }
        let low = format(point.min)
        let high = format(point.max)
        return String(localized: "\(average) (\(low)–\(high))", bundle: .module)
    }
}

/// The small label beside the hover rule: the time, then each series' value.
struct HistoryHoverAnnotation: View {
    let hover: HistoryHover
    let style: Date.FormatStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(hover.date, format: style)
                .foregroundStyle(.secondary)
            ForEach(hover.entries.indices, id: \.self) { index in
                let entry = hover.entries[index]
                HStack(spacing: 4) {
                    Circle().fill(entry.line.color).frame(width: 6, height: 6)
                    Text(entry.line.label)
                    Text(verbatim: entry.text).monospacedDigit()
                }
            }
        }
        .font(.caption)
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
