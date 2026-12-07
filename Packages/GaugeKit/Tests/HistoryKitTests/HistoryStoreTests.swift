import Foundation
import GaugeCore
import Testing

@testable import HistoryKit

@Suite struct HistoryStoreTests {
    private let key = "network.upload"

    private func bucket(_ time: Int64, _ value: Double, count: Int = 1, key: String = "network.upload")
        -> SeriesBucket
    {
        SeriesBucket(
            seriesKey: key, point: HistoryPoint(time: time, min: value, average: value, max: value, count: count))
    }

    private func fileURL(_ directory: URL) -> URL { directory.appendingPathComponent(HistoryStore.fileName) }

    private func all(_ store: HistoryStore, _ range: HistoryRange) async throws -> [HistoryPoint] {
        try await store.points(seriesKeys: [key], range: range, from: .min, to: .max)[key] ?? []
    }

    @Test func freshStoreHasSchemaVersionOne() async throws {
        try await withTemporaryDirectory { directory in
            _ = try HistoryStore(directory: directory)
            #expect(FileManager.default.fileExists(atPath: fileURL(directory).path))
            let probe = try SQLiteProbe(fileURL(directory))
            #expect(try probe.integers("PRAGMA user_version") == [1])
        }
    }

    @Test func writtenBucketsRoundTrip() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let points = [
                HistoryPoint(time: 0, min: 1, average: 2, max: 3, count: 2),
                HistoryPoint(time: 2, min: 4, average: 5, max: 6, count: 1),
                HistoryPoint(time: 4, min: 0, average: 0.5, max: 1, count: 3),
            ]
            let buckets = points.reversed().map { SeriesBucket(seriesKey: key, point: $0) }
            try await store.write(buckets, flushedThrough: 6, now: 6)
            let read = try await store.points(seriesKeys: [key], range: .hour, from: 0, to: 10)
            #expect(read[key] == points)
        }
    }

    @Test func writesToTheSameBucketMerge() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write(
                [SeriesBucket(seriesKey: key, point: HistoryPoint(time: 100, min: 1, average: 2, max: 3, count: 1))],
                flushedThrough: 101, now: 101)
            try await store.write(
                [SeriesBucket(seriesKey: key, point: HistoryPoint(time: 100, min: 0, average: 4, max: 9, count: 3))],
                flushedThrough: 102, now: 102)
            let merged = try await all(store, .hour)
            #expect(merged == [HistoryPoint(time: 100, min: 0, average: 3.5, max: 9, count: 4)])
        }
    }

    @Test func rollupFillsEveryTier() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let start: Int64 = 1_800_000_000
            let rows = stride(from: start, to: start + 7_200, by: 2).map { bucket($0, Double($0 % 7)) }
            try await store.write(rows, flushedThrough: start + 7_200, now: start + 7_200)
            let day = try await all(store, .day)
            let week = try await all(store, .week)
            let month = try await all(store, .month)
            #expect(day.map(\.time) == Array(stride(from: start, to: start + 7_200, by: 60)))
            #expect(week.map(\.time) == Array(stride(from: start, to: start + 7_200, by: 300)))
            #expect(month.map(\.time) == Array(stride(from: start, to: start + 7_200, by: 1_800)))
            #expect(day.allSatisfy { $0.count == 30 })
            #expect(month.allSatisfy { $0.count == 900 && $0.min == 0 && $0.max == 6 })
        }
    }

    @Test func rollupContinuesAcrossWrites() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write([bucket(0, 1), bucket(58, 3)], flushedThrough: 59, now: 59)
            // Nothing is rolled up while the minute is open; reads build it from the finer tier.
            let probe = try SQLiteProbe(fileURL(directory))
            #expect(try probe.integers("SELECT COUNT(*) FROM sample WHERE tier = 1") == [0])
            #expect(try await all(store, .day) == [HistoryPoint(time: 0, min: 1, average: 2, max: 3, count: 2)])
            try await store.write([bucket(60, 5)], flushedThrough: 121, now: 121)
            let day = try await all(store, .day)
            #expect(
                day == [
                    HistoryPoint(time: 0, min: 1, average: 2, max: 3, count: 2),
                    HistoryPoint(time: 60, min: 5, average: 5, max: 5, count: 1),
                ])
        }
    }

    @Test func retentionTrimsEachTier() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let start: Int64 = 1_800_000_000
            let now = start + 7_200
            let rows = stride(from: start, to: now, by: 2).map { bucket($0, 1) }
            try await store.write(rows, flushedThrough: now, now: now)
            let hour = try await all(store, .hour)
            #expect(!hour.isEmpty)
            #expect(hour.allSatisfy { $0.time >= now - 3_602 })
            #expect(try await all(store, .day).first?.time == start)
        }
    }

    @Test func reopeningKeepsData() async throws {
        try await withTemporaryDirectory { directory in
            var store: HistoryStore? = try HistoryStore(directory: directory)
            try await store?.write([bucket(10, 1), bucket(12, 2)], flushedThrough: 14, now: 14)
            store = nil
            let reopened = try HistoryStore(directory: directory)
            #expect(try await all(reopened, .hour).map(\.time) == [10, 12])
            #expect(try await reopened.lastWriteTime() == 14)
        }
    }

    @Test func purgeRemovesRowsAfterNowInEveryTier() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write([bucket(100, 1), bucket(10_000, 2)], flushedThrough: 20_000, now: 100)
            for range in HistoryRange.allCases {
                #expect(try await all(store, range).count == 2)
            }
            try await store.purge(after: 5_000)
            for range in HistoryRange.allCases {
                #expect(try await all(store, range).map(\.time) == [range.bucketStart(100)])
            }
            let probe = try SQLiteProbe(fileURL(directory))
            let watermarks = try probe.integers("SELECT value FROM meta WHERE key LIKE 'rollup.%'")
            #expect(watermarks.count == 3)
            #expect(watermarks.allSatisfy { $0 <= 5_000 })
        }
    }

    @Test func clearRemovesEverything() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write([bucket(0, 1), bucket(10_000, 2)], flushedThrough: 20_000, now: 0)
            try await store.clear()
            for range in HistoryRange.allCases {
                #expect(try await all(store, range).isEmpty)
            }
            #expect(try await store.lastWriteTime() == nil)
            try await store.write([bucket(4, 1)], flushedThrough: 6, now: 6)
            #expect(try await all(store, .hour).count == 1)
        }
    }

    @Test func clearReplacesTheFilesWithAnEmptyStore() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write([bucket(0, 1)], flushedThrough: 2, now: 2)
            let before = try fileNumber(fileURL(directory))
            try await store.clear()
            #expect(try fileNumber(fileURL(directory)) != before)
            #expect(try await all(store, .hour).isEmpty)
            try await store.write([bucket(4, 1)], flushedThrough: 6, now: 6)
            #expect(try await all(store, .hour).count == 1)
        }
    }

    @Test func deleteFilesRemovesTheFileSetAndClosesTheStore() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write([bucket(0, 1)], flushedThrough: 2, now: 2)
            try await store.deleteFiles()
            for suffix in ["", "-wal", "-shm"] {
                #expect(!FileManager.default.fileExists(atPath: fileURL(directory).path + suffix))
            }
            await #expect(throws: HistoryStoreError.self) {
                try await store.write([bucket(4, 1)], flushedThrough: 6, now: 6)
            }
            #expect(!FileManager.default.fileExists(atPath: fileURL(directory).path))
        }
    }

    /// The file's inode, which changes when the file is deleted and created again.
    private func fileNumber(_ url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return try #require(attributes[.systemFileNumber] as? Int)
    }

    @Test func garbageFileIsReplacedWithFreshStore() async throws {
        try await withTemporaryDirectory { directory in
            let garbage = Data((0..<4_096).map { _ in UInt8.random(in: 0...255) })
            try garbage.write(to: fileURL(directory))
            let store = try HistoryStore(directory: directory)
            #expect(try await all(store, .hour).isEmpty)
            try await store.write([bucket(4, 1)], flushedThrough: 6, now: 6)
            #expect(try await all(store, .hour).count == 1)
        }
    }

    @Test func newerSchemaIsMovedAside() async throws {
        try await withTemporaryDirectory { directory in
            do {
                let probe = try SQLiteProbe(fileURL(directory))
                try probe.execute(
                    "CREATE TABLE future(x INTEGER); INSERT INTO future VALUES (1); PRAGMA user_version = 99;")
            }
            let store = try HistoryStore(directory: directory)
            let aside = directory.appendingPathComponent(HistoryStore.unsupportedFileName)
            #expect(FileManager.default.fileExists(atPath: aside.path))
            #expect(try SQLiteProbe(aside).integers("PRAGMA user_version") == [99])
            #expect(try SQLiteProbe(fileURL(directory)).integers("PRAGMA user_version") == [1])
            #expect(try await all(store, .hour).isEmpty)
        }
    }

    @Test func migrationFromEmptyFileCreatesSchema() async throws {
        try await withTemporaryDirectory { directory in
            #expect(FileManager.default.createFile(atPath: fileURL(directory).path, contents: Data()))
            let store = try HistoryStore(directory: directory)
            let probe = try SQLiteProbe(fileURL(directory))
            #expect(try probe.integers("PRAGMA user_version") == [1])
            let tables = try probe.integers(
                "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name IN ('series', 'sample', 'meta')")
            #expect(tables == [3])
            #expect(try await all(store, .hour).isEmpty)
        }
    }

    @Test func pointsReturnsEveryRequestedKey() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write(
                [bucket(0, 1), bucket(0, 2, key: "network.download")], flushedThrough: 2, now: 2)
            let read = try await store.points(
                seriesKeys: [key, "network.download", "cpu.total"], range: .hour, from: 0, to: 0)
            #expect(read[key]?.map(\.average) == [1])
            #expect(read["network.download"]?.map(\.average) == [2])
            #expect(read["cpu.total"] == [])
        }
    }
}
