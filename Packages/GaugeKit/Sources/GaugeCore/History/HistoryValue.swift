import Foundation

/// One named reading a feature reports for history.
public struct HistoryValue: Sendable, Equatable {
    /// Names the series within the feature, such as "cpu.total".
    public let seriesKey: String
    /// The reading.
    public let value: Double

    /// Creates a reading for `seriesKey`.
    public init(_ seriesKey: String, _ value: Double) {
        self.seriesKey = seriesKey
        self.value = value
    }
}

/// One stored bucket of a series.
public struct HistoryPoint: Sendable, Equatable {
    /// Bucket start, Unix seconds UTC.
    public let time: Int64
    /// Smallest reading in the bucket.
    public let min: Double
    /// Mean of the readings in the bucket.
    public let average: Double
    /// Largest reading in the bucket.
    public let max: Double
    /// How many readings the bucket holds.
    public let count: Int

    /// The bucket start as a `Date`.
    public var date: Date { Date(timeIntervalSince1970: TimeInterval(time)) }

    /// Creates a bucket.
    public init(time: Int64, min: Double, average: Double, max: Double, count: Int) {
        self.time = time
        self.min = min
        self.average = average
        self.max = max
        self.count = count
    }
}
