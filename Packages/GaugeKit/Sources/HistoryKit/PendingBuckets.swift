import GaugeCore

/// The recorder's in-memory 2-second buckets that haven't been written yet, per series.
struct PendingBuckets {
    private static let resolution = HistoryRange.hour

    /// Bucket starts to buckets, per series key.
    private var buckets: [String: [Int64: Bucket]] = [:]

    /// True when nothing is waiting to be written.
    var isEmpty: Bool { buckets.isEmpty }

    /// The start of the oldest pending bucket, or nil when empty.
    var oldestStart: Int64? { buckets.values.compactMap { $0.keys.min() }.min() }

    /// The start of the newest pending bucket, or nil when empty.
    var newestStart: Int64? { buckets.values.compactMap { $0.keys.max() }.max() }

    /// Folds `values`, read at `time`, into their series' bucket. Non-finite values are dropped.
    mutating func add(_ values: [HistoryValue], at time: Int64) {
        let start = Self.resolution.bucketStart(time)
        for value in values where value.value.isFinite {
            merge(Bucket(value.value), into: value.seriesKey, at: start)
        }
    }

    /// Puts buckets that failed to write back, merging them with any added since.
    mutating func restore(_ restored: [SeriesBucket]) {
        for bucket in restored where bucket.point.count > 0 {
            merge(Bucket(bucket.point), into: bucket.seriesKey, at: bucket.point.time)
        }
    }

    /// Removes and returns every bucket starting at or before `time`: the closed buckets and the
    /// open bucket's partial contents, so the open bucket starts again from empty.
    mutating func drain(through time: Int64) -> [SeriesBucket] {
        var drained: [SeriesBucket] = []
        for key in buckets.keys.sorted() {
            guard let series = buckets[key] else { continue }
            for start in series.keys.sorted() where start <= time {
                if let bucket = series[start] {
                    drained.append(SeriesBucket(seriesKey: key, point: bucket.point(at: start)))
                }
            }
        }
        keep { $0 > time }
        return drained
    }

    /// Removes everything.
    mutating func removeAll() {
        buckets = [:]
    }

    /// Removes buckets that start before `time`.
    mutating func dropOlder(than time: Int64) {
        keep { $0 >= time }
    }

    /// Keeps the buckets of the `count` newest bucket starts, whatever the clock says they are.
    mutating func keepNewest(_ count: Int) {
        let starts = Set(buckets.values.flatMap(\.keys))
        guard starts.count > count, let cutoff = starts.sorted().suffix(count).first else { return }
        dropOlder(than: cutoff)
    }

    /// Removes buckets that start after `time`.
    mutating func dropNewer(than time: Int64) {
        keep { $0 <= time }
    }

    private mutating func merge(_ bucket: Bucket, into key: String, at start: Int64) {
        let merged = buckets[key]?[start].map { $0.merged(with: bucket) } ?? bucket
        buckets[key, default: [:]][start] = merged
    }

    /// Keeps only buckets whose start satisfies `isKept`, dropping series left empty.
    private mutating func keep(_ isKept: (Int64) -> Bool) {
        buckets = buckets.compactMapValues { series in
            let kept = series.filter { isKept($0.key) }
            return kept.isEmpty ? nil : kept
        }
    }
}
