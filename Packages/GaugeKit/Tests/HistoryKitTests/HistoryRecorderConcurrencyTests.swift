import Foundation
import GaugeCore
import Testing

@testable import HistoryKit

@MainActor
@Suite(.serialized, .timeLimit(.minutes(1))) struct HistoryRecorderConcurrencyTests {
    /// Yields until `condition` holds; no sleeps.
    private func waitUntil(_ condition: () -> Bool) async {
        while !condition() { await Task.yield() }
    }

    @Test(arguments: [false, true])
    func clearDuringAnInFlightWriteWins(writeFails: Bool) async throws {
        let clock = ManualClock(now: recorderTestStart)
        let source = FakeSource()
        let store = GatedStore(firstWriteFails: writeFails)
        let recorder = HistoryRecorder(sources: [source], store: store, clock: clock.historyClock, isEnabled: true)
        await recorder.record(5, source: source, clock: clock)

        let flushing = Task { await recorder.flush() }
        await waitUntil { store.isWriteInFlight }
        let generation = recorder.generation
        let clearing = Task { await recorder.clear() }
        await waitUntil { recorder.generation != generation }
        store.openGate()
        await flushing.value
        await clearing.value

        #expect(await store.accepted.isEmpty)
        #expect(recorder.pending.isEmpty)
        await recorder.flush()
        #expect(await store.accepted.isEmpty)
    }

    @Test func clockMovedBackDuringAFailingWriteDropsFutureBuckets() async throws {
        let clock = ManualClock(now: 10_000)
        let source = FakeSource()
        let store = GatedStore(firstWriteFails: true)
        let recorder = HistoryRecorder(sources: [source], store: store, clock: clock.historyClock, isEnabled: true)
        await recorder.record(5, source: source, clock: clock)

        let flushing = Task { await recorder.flush() }
        await waitUntil { store.isWriteInFlight }
        clock.advance(by: 2, wall: 5_000)
        source.enqueue(upload(4))
        await recorder.tick()
        store.openGate()
        await flushing.value

        #expect(recorder.pending.newestStart == 5_000)
        await recorder.flush()
        #expect(await store.accepted.map(\.point.time) == [5_000])
    }

    @Test func tickDoesNotWaitForTheStore() async throws {
        let clock = ManualClock(now: recorderTestStart)
        let source = FakeSource()
        let store = GatedStore(firstWriteFails: false)
        let recorder = HistoryRecorder(sources: [source], store: store, clock: clock.historyClock, isEnabled: true)
        // The 15th tick queues a flush, which blocks in the store; ticking must go on regardless.
        await recorder.record(HistoryRecorder.flushEveryTicks, source: source, clock: clock)
        await waitUntil { store.isWriteInFlight }
        clock.advance(by: 2)
        await recorder.record(3, source: source, clock: clock)
        #expect(!store.gateTimedOut)
        #expect(recorder.pending.newestStart == clock.now)
        store.openGate()
        await recorder.flush()
        #expect(await store.accepted.count == HistoryRecorder.flushEveryTicks + 3)
    }
}
