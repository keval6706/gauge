import Foundation
import GaugeCore
import Testing

@testable import HistoryKit

/// Pins when the recorder opens the store and deletes its files: never while history is off,
/// lazily when it is turned on, and a fresh empty file after Clear History (spec §5.8).
@MainActor
@Suite struct HistoryRecorderFilesTests {
    /// Opens a real store in `directory` each time it is asked, counting the calls.
    private final class StoreOpener: Sendable {
        let directory: URL
        private let calls = Counter()

        init(_ directory: URL) { self.directory = directory }

        var count: Int { get async { await calls.value } }

        func open() async -> (any HistoryStoring)? {
            await calls.increment()
            return try? HistoryStore(directory: directory)
        }
    }

    private actor Counter {
        private(set) var value = 0
        func increment() { value += 1 }
    }

    /// Rows in the finest tier of the history file.
    private func recordedRows(_ directory: URL) throws -> Int64 {
        try SQLiteProbe(historyFile(in: directory)).integers("SELECT count(*) FROM sample WHERE tier = 0").first ?? 0
    }

    private func makeRecorder(_ opener: StoreOpener, clock: ManualClock, source: FakeSource, isEnabled: Bool)
        -> HistoryRecorder
    {
        HistoryRecorder(sources: [source], clock: clock.historyClock, isEnabled: isEnabled) {
            await opener.open()
        }
    }

    @Test func startingWhileOffNeverOpensTheStore() async throws {
        try await withTemporaryDirectory { directory in
            let opener = StoreOpener(directory)
            let source = FakeSource()
            let clock = ManualClock(now: recorderTestStart)
            let recorder = makeRecorder(opener, clock: clock, source: source, isEnabled: false)
            recorder.start(sampler: Sampler())
            await recorder.record(20, source: source, clock: clock)
            await recorder.flush()
            recorder.stop()
            #expect(await opener.count == 0)
            #expect(!recorder.isAvailable)
            #expect(!FileManager.default.fileExists(atPath: historyFile(in: directory).path))
        }
    }

    @Test func startingWhileOnOpensTheStore() async throws {
        try await withTemporaryDirectory { directory in
            let opener = StoreOpener(directory)
            let recorder = makeRecorder(
                opener, clock: ManualClock(now: recorderTestStart), source: FakeSource(), isEnabled: true)
            recorder.start(sampler: Sampler())
            await recorder.waitForQueuedWork()
            recorder.stop()
            #expect(await opener.count == 1)
            #expect(recorder.isAvailable)
            #expect(FileManager.default.fileExists(atPath: historyFile(in: directory).path))
        }
    }

    @Test func turningOffDeletesTheFilesUntilTurnedOnAgain() async throws {
        try await withTemporaryDirectory { directory in
            let opener = StoreOpener(directory)
            let source = FakeSource()
            let clock = ManualClock(now: recorderTestStart)
            let recorder = makeRecorder(opener, clock: clock, source: source, isEnabled: true)
            recorder.start(sampler: Sampler())
            await recorder.waitForQueuedWork()
            await recorder.record(15, source: source, clock: clock)
            await recorder.waitForQueuedWork()
            let recorded = try recordedRows(directory)
            #expect(recorded == 15)

            await recorder.setEnabled(false)
            await recorder.record(15, source: source, clock: clock)
            await recorder.flush()
            for suffix in ["", "-wal", "-shm"] {
                #expect(!FileManager.default.fileExists(atPath: historyFile(in: directory).path + suffix))
            }
            #expect(!recorder.isAvailable)

            await recorder.setEnabled(true)
            #expect(recorder.isAvailable)
            clock.advance(by: 2)
            await recorder.record(3, source: source, clock: clock)
            let result = await recorder.points(seriesKeys: [uploadKey], range: .hour)
            recorder.stop()
            #expect(result.success?[uploadKey]?.count == 3)
            #expect(await opener.count == 2)
        }
    }

    @Test func turningOffAndStraightBackOnStillDeletesTheOldHistory() async throws {
        try await withTemporaryDirectory { directory in
            let opener = StoreOpener(directory)
            let source = FakeSource()
            let clock = ManualClock(now: recorderTestStart)
            let recorder = makeRecorder(opener, clock: clock, source: source, isEnabled: true)
            recorder.start(sampler: Sampler())
            await recorder.waitForQueuedWork()
            await recorder.record(15, source: source, clock: clock)
            await recorder.waitForQueuedWork()
            let recorded = try recordedRows(directory)
            #expect(recorded == 15)

            // Off, then on before off's delete has run.
            let off = Task { await recorder.setEnabled(false) }
            let on = Task { await recorder.setEnabled(true) }
            await off.value
            await on.value
            await recorder.waitForQueuedWork()
            let result = await recorder.points(seriesKeys: [uploadKey], range: .hour)
            recorder.stop()
            #expect(recorder.isEnabled)
            #expect(result.success?[uploadKey] ?? [] == [])
        }
    }

    @Test func clearLeavesAFreshEmptyFileAndRecordingContinues() async throws {
        try await withTemporaryDirectory { directory in
            let opener = StoreOpener(directory)
            let source = FakeSource()
            let clock = ManualClock(now: recorderTestStart)
            let recorder = makeRecorder(opener, clock: clock, source: source, isEnabled: true)
            recorder.start(sampler: Sampler())
            await recorder.waitForQueuedWork()
            await recorder.record(15, source: source, clock: clock)
            await recorder.waitForQueuedWork()
            let recorded = try recordedRows(directory)
            #expect(recorded == 15)

            await recorder.clear()
            #expect(FileManager.default.fileExists(atPath: historyFile(in: directory).path))
            let probe = try SQLiteProbe(historyFile(in: directory))
            #expect(try probe.integers("SELECT count(*) FROM sample") == [0])

            clock.advance(by: 2)
            await recorder.record(2, source: source, clock: clock)
            let result = await recorder.points(seriesKeys: [uploadKey], range: .hour)
            recorder.stop()
            #expect(result.success?[uploadKey]?.count == 2)
        }
    }

    @Test func turningOnPurgesHistoryWrittenInTheFuture() async throws {
        try await withTemporaryDirectory { directory in
            let future = recorderTestStart + 10_000
            let earlier = try HistoryStore(directory: directory)
            let point = HistoryPoint(time: future, min: 1, average: 1, max: 1, count: 1)
            try await earlier.write(
                [SeriesBucket(seriesKey: uploadKey, point: point)], flushedThrough: future, now: future)

            let opener = StoreOpener(directory)
            let recorder = makeRecorder(
                opener, clock: ManualClock(now: recorderTestStart), source: FakeSource(), isEnabled: false)
            await recorder.setEnabled(true)
            await recorder.waitForQueuedWork()
            let result = await recorder.points(seriesKeys: [uploadKey], range: .day)
            #expect(result.success?[uploadKey] ?? [] == [])
        }
    }
}
