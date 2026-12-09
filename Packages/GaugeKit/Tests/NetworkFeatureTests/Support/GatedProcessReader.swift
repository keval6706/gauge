import os

@testable import NetworkFeature

/// A process reader whose reads last until the test releases them, like a nettop run, and
/// which records how many overlap and how many were cancelled.
///
/// With `honoursCancellation` off, a cancelled read keeps going until released, like a
/// process that takes a moment to end.
final class GatedProcessReader: NetworkProcessReading {
    private struct State {
        var reads = 0
        var active = 0
        var mostActive = 0
        var cancellations = 0
        var isReleased = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let honoursCancellation: Bool

    init(honoursCancellation: Bool = true) {
        self.honoursCancellation = honoursCancellation
    }

    /// Reads started so far.
    var readCount: Int { state.withLock { $0.reads } }
    /// Reads running now.
    var activeCount: Int { state.withLock { $0.active } }
    /// The most reads ever running at once.
    var mostActive: Int { state.withLock { $0.mostActive } }
    /// Reads that ended because they were cancelled.
    var cancellations: Int { state.withLock { $0.cancellations } }

    /// Lets every read, running or to come, finish.
    func release() {
        state.withLock { $0.isReleased = true }
    }

    func read() async throws -> [ProcessTraffic] {
        state.withLock {
            $0.reads += 1
            $0.active += 1
            $0.mostActive = max($0.mostActive, $0.active)
        }
        defer { state.withLock { $0.active -= 1 } }
        while !state.withLock({ $0.isReleased }) {
            if honoursCancellation, Task.isCancelled {
                state.withLock { $0.cancellations += 1 }
                throw CancellationError()
            }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return []
    }
}
