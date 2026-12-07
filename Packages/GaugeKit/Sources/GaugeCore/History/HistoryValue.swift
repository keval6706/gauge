import Foundation

/// One named reading a feature reports for history.
public struct HistoryValue: Sendable, Equatable {
    public let seriesKey: String
    public let value: Double

    public init(_ seriesKey: String, _ value: Double) {
        self.seriesKey = seriesKey
        self.value = value
    }
}

/// One stored bucket of a series.
public struct HistoryPoint: Sendable, Equatable {
    /// Bucket start, Unix seconds UTC.
    public let time: Int64
    public let min: Double
    public let average: Double
    public let max: Double
    public let count: Int

    public var date: Date { Date(timeIntervalSince1970: TimeInterval(time)) }

    public init(time: Int64, min: Double, average: Double, max: Double, count: Int) {
        self.time = time
        self.min = min
        self.average = average
        self.max = max
        self.count = count
    }
}
