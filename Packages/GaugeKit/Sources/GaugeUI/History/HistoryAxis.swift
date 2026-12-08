import Foundation
import GaugeCore

/// Where a history chart's grid lines and axis labels go.
enum HistoryAxis {
    /// The most grid lines across the value axis.
    static let maxValueTicks = 5

    /// Round values inside `domain`, at most ``maxValueTicks`` of them: multiples of 1, 2 or 5
    /// times a power of ten. A domain without height gives only its start.
    static func valueTicks(in domain: ClosedRange<Double>) -> [Double] {
        let span = domain.upperBound - domain.lowerBound
        guard span > 0, span.isFinite else { return [domain.lowerBound] }
        let firstExponent = Int(log10(span).rounded(.down)) - 2
        for exponent in firstExponent...(firstExponent + 4) {
            for multiple in [1.0, 2.0, 5.0] {
                let ticks = multiples(of: multiple, exponent: exponent, in: domain)
                if ticks.count <= maxValueTicks { return ticks }
            }
        }
        return [domain.lowerBound]
    }

    /// Every multiple of `multiple` × 10^`exponent` inside `domain`.
    private static func multiples(of multiple: Double, exponent: Int, in domain: ClosedRange<Double>) -> [Double] {
        let power = pow(10, Double(abs(exponent)))
        // Dividing by a whole power keeps values such as 0.6 exact, where 3 × 0.2 isn't.
        let value = { (index: Double) in exponent < 0 ? index * multiple / power : index * multiple * power }
        let step = value(1)
        let slack = 1e-9
        let first = (domain.lowerBound / step - slack).rounded(.up)
        let last = (domain.upperBound / step + slack).rounded(.down)
        guard first <= last, last - first < 1_000 else { return [] }
        // Adding zero turns a negative zero, which would be written "-0", into plain zero.
        return stride(from: first, through: last, by: 1).map { value($0) + 0 }
    }

    /// The labelled times inside `window`, oldest first: quarter hours for 1 Hour, every six
    /// hours for 24 Hours, every midnight for 7 Days and every seventh midnight for 30 Days.
    static func timeTicks(_ range: HistoryRange, in window: ClosedRange<Date>, calendar: Calendar) -> [Date] {
        guard window.lowerBound < window.upperBound else { return [] }
        let candidates: [Date]
        switch range {
        case .hour:
            let start = calendar.dateInterval(of: .hour, for: window.lowerBound)?.start ?? window.lowerBound
            candidates = (0...8).compactMap { calendar.date(byAdding: .minute, value: 15 * $0, to: start) }
        case .day:
            let start = calendar.startOfDay(for: window.lowerBound)
            candidates = (0...8).compactMap { calendar.date(byAdding: .hour, value: 6 * $0, to: start) }
        case .week:
            let latest = calendar.startOfDay(for: window.upperBound)
            candidates = (0...7).compactMap { calendar.date(byAdding: .day, value: -$0, to: latest) }
        case .month:
            let latest = calendar.startOfDay(for: window.upperBound)
            candidates = (0...4).compactMap { calendar.date(byAdding: .day, value: -7 * $0, to: latest) }
        }
        return candidates.filter(window.contains).sorted()
    }

    /// How a time tick is written: "6:15 PM", "6 PM", "Mon" or "8 Dec".
    static func timeLabelStyle(for range: HistoryRange) -> Date.FormatStyle {
        switch range {
        case .hour: .dateTime.hour().minute()
        case .day: .dateTime.hour()
        case .week: .dateTime.weekday(.abbreviated)
        case .month: .dateTime.day().month(.abbreviated)
        }
    }
}
