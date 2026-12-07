import GaugeCore

/// A running min, max, sum and count for one bucket of one series.
struct Bucket: Sendable, Equatable {
    var min: Double
    var max: Double
    var sum: Double
    var count: Int

    /// A bucket holding one reading.
    init(_ value: Double) {
        min = value
        max = value
        sum = value
        count = 1
    }

    /// A bucket holding a stored point's readings.
    init(_ point: HistoryPoint) {
        min = point.min
        max = point.max
        sum = point.average * Double(point.count)
        count = point.count
    }

    /// The mean of the readings.
    var average: Double { count > 0 ? sum / Double(count) : 0 }

    /// Adds one reading.
    mutating func fold(_ value: Double) {
        self = merged(with: Bucket(value))
    }

    /// Both buckets' readings together: min of mins, max of maxes and the count-weighted mean.
    func merged(with other: Bucket) -> Bucket {
        var result = self
        result.min = Swift.min(min, other.min)
        result.max = Swift.max(max, other.max)
        result.sum = sum + other.sum
        result.count = count + other.count
        return result
    }

    /// The bucket as a stored point starting at `time`.
    func point(at time: Int64) -> HistoryPoint {
        HistoryPoint(time: time, min: min, average: average, max: max, count: count)
    }
}
