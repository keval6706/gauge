import Foundation
import GaugeCore
import Testing

@testable import HistoryKit

/// Regression tests for keeping the store correct and writable after clears, bad input and damage.
@Suite struct HistoryStoreRecoveryTests {
    private func bucket(_ key: String, _ time: Int64, _ value: Double, count: Int = 1) -> SeriesBucket {
        SeriesBucket(
            seriesKey: key, point: HistoryPoint(time: time, min: value, average: value, max: value, count: count))
    }

    private func fileURL(_ directory: URL) -> URL { directory.appendingPathComponent(HistoryStore.fileName) }

    private func hour(_ store: HistoryStore, _ key: String) async throws -> [HistoryPoint] {
        try await store.points(seriesKeys: [key], range: .hour, from: .min, to: .max)[key] ?? []
    }

    @Test func seriesStayDistinctAfterClearAndReopen() async throws {
        try await withTemporaryDirectory { directory in
            var store: HistoryStore? = try HistoryStore(directory: directory)
            try await store?.write([bucket("a", 0, 1)], flushedThrough: 2, now: 2)
            try await store?.clear()
            try await store?.write([bucket("a", 2, 2)], flushedThrough: 4, now: 4)
            store = nil
            let reopened = try HistoryStore(directory: directory)
            try await reopened.write([bucket("b", 4, 3)], flushedThrough: 6, now: 6)
            try await reopened.write([bucket("a", 6, 4)], flushedThrough: 8, now: 8)
            #expect(try await hour(reopened, "a").map(\.average) == [2, 4])
            #expect(try await hour(reopened, "b").map(\.average) == [3])
        }
    }

    @Test func nonFiniteOrEmptyBucketsAreSkipped() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write(
                [
                    bucket("a", 0, 1), bucket("a", 2, .nan), bucket("a", 4, .infinity),
                    bucket("a", 6, 5, count: 0), bucket("a", 8, 2),
                ], flushedThrough: 10, now: 10)
            #expect(try await hour(store, "a").map(\.time) == [0, 8])
        }
    }

    @Test func wrongSampleTableIsReplacedWithFreshStore() async throws {
        try await withTemporaryDirectory { directory in
            do {
                let probe = try SQLiteProbe(fileURL(directory))
                try probe.execute(
                    """
                    CREATE TABLE series(id INTEGER PRIMARY KEY, key TEXT NOT NULL UNIQUE);
                    CREATE TABLE sample(x INTEGER);
                    CREATE TABLE meta(key TEXT PRIMARY KEY, value INTEGER NOT NULL) WITHOUT ROWID;
                    PRAGMA user_version = 1;
                    """)
            }
            let store = try HistoryStore(directory: directory)
            #expect(try await hour(store, "a").isEmpty)
            try await store.write([bucket("a", 0, 1)], flushedThrough: 2, now: 2)
            #expect(try await hour(store, "a").count == 1)
        }
    }

    @Test func versionZeroFileWithForeignSampleTableIsReplaced() async throws {
        try await withTemporaryDirectory { directory in
            do {
                let probe = try SQLiteProbe(fileURL(directory))
                try probe.execute("CREATE TABLE sample(x INTEGER);")
            }
            let store = try HistoryStore(directory: directory)
            try await store.write([bucket("a", 0, 1)], flushedThrough: 2, now: 2)
            #expect(try await hour(store, "a").count == 1)
        }
    }

    @Test func zeroedPageOnDiskRecovers() async throws {
        try await withTemporaryDirectory { directory in
            var store: HistoryStore? = try HistoryStore(directory: directory)
            let rows = stride(from: Int64(0), to: 3_600, by: 2).map { bucket("a", $0, 1) }
            try await store?.write(rows, flushedThrough: 3_600, now: 3_600)
            store = nil
            let handle = try FileHandle(forWritingTo: fileURL(directory))
            try handle.seek(toOffset: 4_096)
            try handle.write(contentsOf: Data(count: 4_096))
            try handle.close()
            let reopened = try HistoryStore(directory: directory)
            _ = try? await hour(reopened, "a")
            try await reopened.write([bucket("a", 0, 1)], flushedThrough: 2, now: 2)
            #expect(try await hour(reopened, "a").map(\.time) == [0])
        }
    }

    @Test func corruptionFoundAfterOpenReplacesTheFile() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            try await store.write([bucket("a", 0, 1)], flushedThrough: 2, now: 2)
            await store.injectFaultForTesting(.corruption("injected"))
            await #expect(throws: HistoryStoreError.self) { try await hour(store, "a") }
            #expect(try await hour(store, "a").isEmpty)
            try await store.write([bucket("a", 4, 1)], flushedThrough: 6, now: 6)
            #expect(try await hour(store, "a").map(\.time) == [4])
        }
    }
}
