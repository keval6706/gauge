import Dispatch
import GaugeCore
import HistoryKit
import os

/// A store whose first write signals that it has started, then holds the store's actor until
/// the test opens the gate, so a test can act while that write is in flight. The first write
/// then succeeds or throws, as chosen; later writes succeed.
///
/// `HistoryStoring.write` is synchronous, so the gate blocks one cooperative thread; the main
/// actor stays free.
actor GatedStore: HistoryStoring {
    struct WriteFailed: Error {}

    /// How long a write waits at the gate before giving up.
    static let gateTimeout: DispatchTimeInterval = .seconds(5)

    private let firstWriteFails: Bool
    private let gate = DispatchSemaphore(value: 0)
    private let entered = OSAllocatedUnfairLock(initialState: false)
    private let timedOut = OSAllocatedUnfairLock(initialState: false)
    private var writes = 0
    private(set) var accepted: [SeriesBucket] = []

    init(firstWriteFails: Bool) {
        self.firstWriteFails = firstWriteFails
    }

    /// Whether the first write has started and is waiting at the gate.
    nonisolated var isWriteInFlight: Bool { entered.withLock { $0 } }

    /// Whether the first write gave up waiting at the gate: something held the main actor
    /// waiting for the write, so the test could never open the gate.
    nonisolated var gateTimedOut: Bool { timedOut.withLock { $0 } }

    /// Lets the waiting write finish.
    nonisolated func openGate() {
        gate.signal()
    }

    func write(_ buckets: [SeriesBucket], flushedThrough: Int64, now: Int64) throws {
        writes += 1
        guard writes == 1 else {
            accepted.append(contentsOf: buckets)
            return
        }
        entered.withLock { $0 = true }
        // Bounded, so a recorder that waits on this write fails the test rather than hanging it.
        let opened = gate.wait(timeout: .now() + Self.gateTimeout) == .success
        if !opened { timedOut.withLock { $0 = true } }
        if firstWriteFails || !opened { throw WriteFailed() }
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
