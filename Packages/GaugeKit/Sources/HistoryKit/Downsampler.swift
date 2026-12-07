import GaugeCore

/// The maths of rolling finer tiers up into coarser ones and trimming old rows.
enum Downsampler {
    /// Groups finer rows by `range.bucketStart`, merging min, max and the count-weighted mean.
    static func rollUp(_ rows: [HistoryPoint], to range: HistoryRange) -> [HistoryPoint] {
        var buckets: [Int64: Bucket] = [:]
        for row in rows {
            let start = range.bucketStart(row.time)
            let bucket = Bucket(row)
            buckets[start] = buckets[start].map { $0.merged(with: bucket) } ?? bucket
        }
        return buckets.keys.sorted().compactMap { start in buckets[start]?.point(at: start) }
    }

    /// A tier's `stored` rows followed by its buckets not rolled up yet, rolled up from the `finer`
    /// rows after its watermark, keeping those with `start <= time <= end`.
    ///
    /// After the clock moved back, the bucket holding the new now is both stored and open until
    /// the next write rebuilds it; the open one, which is the rebuilt one, wins.
    static func withOpenBuckets(
        _ stored: [HistoryPoint], finer: [HistoryPoint], range: HistoryRange, from start: Int64, to end: Int64
    ) -> [HistoryPoint] {
        let open = rollUp(finer, to: range).filter { $0.time >= start && $0.time <= end }
        let openTimes = Set(open.map(\.time))
        return stored.filter { !openTimes.contains($0.time) } + open
    }

    /// Per coarser tier: day = day.bucketStart(flushedThrough); week from day's; month from week's.
    ///
    /// Buckets before a tier's horizon are closed, so they can be rolled up for good.
    static func horizons(flushedThrough: Int64) -> [HistoryRange: Int64] {
        var horizons: [HistoryRange: Int64] = [:]
        var horizon = flushedThrough
        for range in HistoryRange.allCases where range.finer != nil {
            horizon = range.bucketStart(horizon)
            horizons[range] = horizon
        }
        return horizons
    }

    /// The time before which `range`'s rows are deleted: now - retention - resolution.
    static func trimCutoff(for range: HistoryRange, now: Int64) -> Int64 {
        now - range.retention - range.resolution
    }
}
