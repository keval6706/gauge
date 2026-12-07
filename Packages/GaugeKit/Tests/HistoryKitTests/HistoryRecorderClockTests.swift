import Foundation
import GaugeCore
import Testing

@testable import HistoryKit

@MainActor
@Suite struct HistoryRecorderClockTests {
    private func makeRecorder(_ store: HistoryStore, clock: ManualClock, source: FakeSource) -> HistoryRecorder {
        HistoryRecorder(sources: [source], store: store, clock: clock.historyClock, isEnabled: true)
    }

    @Test func backwardClockJumpPurgesFutureRows() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let clock = ManualClock(now: 10_000)
            let source = FakeSource()
            let recorder = makeRecorder(store, clock: clock, source: source)
            await recorder.record(20, source: source, clock: clock)
            await recorder.flush()
            #expect(try await storedPoints(store).count == 20)

            clock.advance(by: 2, wall: 5_000)
            source.enqueue(upload(4))
            await recorder.tick()
            await recorder.flush()
            for range in HistoryRange.allCases {
                #expect(try await storedPoints(store, range).allSatisfy { $0.time <= 5_002 })
            }
            #expect(try await storedPoints(store).map(\.time) == [5_000])
        }
    }

    @Test func backwardJumpDropsBufferedBucketsAfterNow() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let clock = ManualClock(now: 10_000)
            let source = FakeSource()
            let recorder = makeRecorder(store, clock: clock, source: source)
            await recorder.record(5, source: source, clock: clock)
            clock.advance(by: 2, wall: 5_000)
            source.enqueue(upload(4))
            await recorder.tick()
            #expect(recorder.pending.newestStart == 5_000)
        }
    }

    @Test func smallSlewIsIgnored() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let clock = ManualClock(now: 10_000)
            let source = FakeSource()
            let recorder = makeRecorder(store, clock: clock, source: source)
            await recorder.record(5, source: source, clock: clock)
            await recorder.flush()
            clock.advance(by: 2, wall: 10_000 - 30)
            await recorder.tick()
            await recorder.flush()
            #expect(try await storedPoints(store).count == 5)
        }
    }

    @Test func launchAfterClockMovedBackPurges() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let first = ManualClock(now: 10_000)
            let source = FakeSource()
            let recorder = makeRecorder(store, clock: first, source: source)
            await recorder.record(3, source: source, clock: first)
            await recorder.flush()
            #expect(try await storedPoints(store).count == 3)

            let sampler = Sampler()
            let relaunched = makeRecorder(store, clock: ManualClock(now: 5_000), source: source)
            relaunched.start(sampler: sampler)
            await relaunched.flush()
            relaunched.stop()
            #expect(try await storedPoints(store).isEmpty)
            #expect(try await store.lastWriteTime() == 5_000)
        }
    }

    @Test func launchWithinToleranceKeepsHistory() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let first = ManualClock(now: 10_000)
            let source = FakeSource()
            let recorder = makeRecorder(store, clock: first, source: source)
            await recorder.record(3, source: source, clock: first)
            await recorder.flush()

            let relaunched = makeRecorder(store, clock: ManualClock(now: 10_000 - 30), source: source)
            relaunched.start(sampler: Sampler())
            await relaunched.flush()
            relaunched.stop()
            #expect(try await storedPoints(store).count == 3)
        }
    }

    @Test func forwardJumpLeavesAGap() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let clock = ManualClock(now: 1_000)
            let source = FakeSource()
            let recorder = makeRecorder(store, clock: clock, source: source)
            await recorder.record(2, source: source, clock: clock)
            clock.advance(by: 2, wall: clock.now + 3_600)
            source.enqueue(upload(1))
            await recorder.tick()
            await recorder.flush()
            let points = try await storedPoints(store)
            #expect(points.map(\.time) == [1_000, 1_002, 4_602])
            #expect(HistorySegments.split(points, gapThreshold: 15).count == 2)
        }
    }

    @Test(.timeLimit(.minutes(1))) func startSubscribesToTheSamplersAfterPhase() async throws {
        try await withTemporaryDirectory { directory in
            let store = try HistoryStore(directory: directory)
            let source = FakeSource(values: [upload(1)])
            let recorder = makeRecorder(store, clock: ManualClock(now: 10_000), source: source)
            let sampler = Sampler(interval: .seconds(3_600))
            recorder.start(sampler: sampler)
            sampler.start()
            // The first tick fires at once; wait for it to drain the source without sleeping.
            while source.hasQueuedValues { await Task.yield() }
            sampler.stop()
            recorder.stop()
            await recorder.flush()
            #expect(try await storedPoints(store).map(\.max) == [1])
        }
    }
}
