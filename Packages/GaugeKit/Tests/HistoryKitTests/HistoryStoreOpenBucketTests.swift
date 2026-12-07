import Foundation
import GaugeCore
import Testing

@testable import HistoryKit

/// The coarser ranges show the latest data before their bucket closes: the buckets not rolled up
/// yet are built from the finer tier when read, so 7 Days and 30 Days aren't empty for the first
/// 5 or 30 minutes of history.
@Suite struct HistoryStoreOpenBucketTests {
    private let key = "cpu.user"
    /// A start on a 30-minute boundary.
    private let start: Int64 = 1_800_000_000

    /// Tier-0 buckets every 2 s over `[from, to)`, each holding `value`.
    private func rows(from: Int64, to: Int64, value: Double = 1) -> [SeriesBucket] {
        stride(from: from, to: to, by: 2).map {
            SeriesBucket(
                seriesKey: key, point: HistoryPoint(time: $0, min: value, average: value, max: value, count: 1))
        }
    }

    private func all(_ store: HistoryStore, _ range: HistoryRange) async throws -> [HistoryPoint] {
        try await store.points(seriesKeys: [key], range: range, from: .min, to: .max)[key] ?? []
    }

    /// Twelve minutes in: 30 Days has no closed bucket yet and 7 Days has two of its three.
    @Test func openBucketsAreBuiltFromTheFinerTier() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let now = start + 720
            try await store.write(rows(from: start, to: now), flushedThrough: now, now: now)
            let week = try await all(store, .week)
            #expect(week.map(\.time) == [start, start + 300, start + 600])
            #expect(week.map(\.count) == [150, 150, 60])
            let month = try await all(store, .month)
            #expect(month == [HistoryPoint(time: start, min: 1, average: 1, max: 1, count: 360)])
        }
    }

    /// Readings still in the open 2-second bucket's minute reach every range.
    @Test func theOpenBucketsIncludeTheLatestFlush() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write(rows(from: start, to: start + 30), flushedThrough: start + 30, now: start + 30)
            for range in HistoryRange.allCases {
                let points = try await all(store, range)
                #expect(
                    points.map(\.time) == (range == .hour ? Array(stride(from: start, to: start + 30, by: 2)) : [start])
                )
                if range != .hour { #expect(points.first?.count == 15) }
            }
        }
    }

    /// An open bucket outside the asked window is left out, like a stored one.
    @Test func openBucketsHonourTheWindow() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let now = start + 720
            try await store.write(rows(from: start, to: now), flushedThrough: now, now: now)
            let read = try await store.points(seriesKeys: [key], range: .month, from: start + 1, to: now)
            #expect(read[key] == [])
            let week = try await store.points(seriesKeys: [key], range: .week, from: start, to: start + 599)
            #expect(week[key]?.map(\.time) == [start, start + 300])
        }
    }

    /// After the clock moved back, the bucket holding the new now is both stored and open
    /// until the next write rebuilds it; it is drawn once.
    @Test func aBucketIsNeverReadTwice() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let now = start + 7_200
            try await store.write(rows(from: start, to: now), flushedThrough: now, now: now)
            try await store.purge(after: start + 4_000)
            for range in HistoryRange.allCases {
                let times = try await all(store, range).map(\.time)
                #expect(times == times.sorted())
                #expect(Set(times).count == times.count)
            }
        }
    }

    @Test func anUnknownKeyHasNoOpenBuckets() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write(rows(from: start, to: start + 30), flushedThrough: start + 30, now: start + 30)
            let read = try await store.points(seriesKeys: ["nope"], range: .month, from: .min, to: .max)
            #expect(read["nope"] == [])
        }
    }
}
