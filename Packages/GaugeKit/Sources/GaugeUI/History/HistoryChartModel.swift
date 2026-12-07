import GaugeCore
import SwiftUI

/// Everything one chart draws, worked out once per load so hovering never recomputes it.
struct HistoryChartModel {
    let spec: HistoryChartSpec
    let range: HistoryRange
    /// Each series' buckets with non-finite values dropped, oldest first.
    let buckets: [String: [HistoryPoint]]
    let domain: ClosedRange<Double>
    let marks: [HistoryMark]
    /// The VoiceOver summary, one sentence per series with data.
    let summary: [String]

    init(spec: HistoryChartSpec, range: HistoryRange, points: [String: [HistoryPoint]]) {
        let buckets = Dictionary(
            uniqueKeysWithValues: spec.seriesKeys.map { key in
                (key, (points[key] ?? []).filter { $0.min.isFinite && $0.average.isFinite && $0.max.isFinite })
            })
        let domain = HistoryChartMath.domain(spec.scale, layout: spec.layout, points: buckets)
        self.spec = spec
        self.range = range
        self.buckets = buckets
        self.domain = domain
        self.marks = HistoryMark.marks(spec: spec, range: range, buckets: buckets, domain: domain)
        self.summary = HistoryChartMath.summary(spec, points: buckets)
    }

    var isMirrored: Bool {
        if case .mirrored = spec.layout { return true }
        return false
    }

    /// Mirrored charts and signed scales get a zero line.
    var showsZeroRule: Bool {
        if case .signedPeak = spec.scale { return true }
        return isMirrored
    }
}

/// One plotted bucket: a band from `low` to `high` and the `average` line, already negated
/// for the lower half of a mirrored chart and clamped to the value axis.
struct HistoryMark: Identifiable {
    /// The line's index in the spec and the bucket time: unique within one chart.
    struct Key: Hashable {
        let seriesIndex: Int
        let time: Int64
    }

    let id: Key
    /// The Swift Charts series, "<key>#<n>" for the n-th continuous run.
    let series: String
    let color: Color
    let date: Date
    let low: Double
    let average: Double
    let high: Double
    /// The only bucket of its run, so it draws as a point (a line needs two).
    let isLone: Bool

    /// Every bucket of `spec`, one Swift Charts series per continuous run.
    static func marks(
        spec: HistoryChartSpec, range: HistoryRange, buckets: [String: [HistoryPoint]],
        domain: ClosedRange<Double>
    ) -> [HistoryMark] {
        let downKey: String? = if case .mirrored(_, let down) = spec.layout { down.seriesKey } else { nil }
        let clamp = { (value: Double) in min(max(value, domain.lowerBound), domain.upperBound) }
        return spec.lines.enumerated().flatMap { seriesIndex, line in
            let isDown = line.seriesKey == downKey
            let runs = HistorySegments.split(buckets[line.seriesKey] ?? [], gapThreshold: range.gapThreshold)
            return runs.enumerated().flatMap { runIndex, run in
                run.map { point in
                    HistoryMark(
                        id: Key(seriesIndex: seriesIndex, time: point.time),
                        series: "\(line.seriesKey)#\(runIndex)", color: line.color, date: point.date,
                        low: clamp(isDown ? -point.max : point.min),
                        average: clamp(isDown ? -point.average : point.average),
                        high: clamp(isDown ? -point.min : point.max), isLone: run.count == 1)
                }
            }
        }
    }
}
