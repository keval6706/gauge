import os

@testable import NetworkFeature

/// A process reader that answers from a script, then repeats its last answer, and counts reads.
final class FakeProcessReader: NetworkProcessReading {
    private let state: OSAllocatedUnfairLock<(script: [Result<[ProcessTraffic], ReadFailure>], reads: Int)>

    init(_ script: [Result<[ProcessTraffic], ReadFailure>] = [.success([])]) {
        state = OSAllocatedUnfairLock(initialState: (script, 0))
    }

    var readCount: Int { state.withLock { $0.reads } }

    func read() async throws -> [ProcessTraffic] {
        let next = state.withLock { state -> Result<[ProcessTraffic], ReadFailure> in
            state.reads += 1
            return state.script.count > 1 ? state.script.removeFirst() : state.script.first ?? .success([])
        }
        return try next.get()
    }
}
