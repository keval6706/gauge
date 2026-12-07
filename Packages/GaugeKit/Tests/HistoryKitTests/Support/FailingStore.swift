import GaugeCore
import HistoryKit

/// A store whose writes fail until `failing` is false, recording every bucket it accepted.
actor FailingStore: HistoryStoring {
    struct WriteFailed: Error {}

    private(set) var failing = true
    private(set) var accepted: [SeriesBucket] = []

    func setFailing(_ isFailing: Bool) {
        failing = isFailing
    }

    func write(_ buckets: [SeriesBucket], flushedThrough: Int64, now: Int64) throws {
        if failing { throw WriteFailed() }
        accepted.append(contentsOf: buckets)
    }

    func points(seriesKeys: [String], range: HistoryRange, from start: Int64, to end: Int64) throws
        -> [String: [HistoryPoint]]
    {
        var result: [String: [HistoryPoint]] = [:]
        for key in seriesKeys {
            result[key] = accepted.filter { $0.seriesKey == key && (start...end).contains($0.point.time) }
                .map(\.point)
        }
        return result
    }

    func purge(after now: Int64) throws {
        accepted.removeAll { $0.point.time > now }
    }

    func lastWriteTime() throws -> Int64? { nil }

    func clear() throws {
        accepted = []
    }

    func deleteFiles() throws {
        accepted = []
    }
}
