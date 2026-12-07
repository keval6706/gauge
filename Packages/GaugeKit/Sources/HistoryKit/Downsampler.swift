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
