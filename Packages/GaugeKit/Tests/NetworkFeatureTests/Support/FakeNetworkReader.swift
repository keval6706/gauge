import NetworkFeature
import os

/// The error a `FakeNetworkReader` throws for a scripted failure or once its script runs out.
struct ReadFailure: Error {}

/// A reader that returns scripted results in order, then fails once exhausted.
///
/// Thread-safe without `@unchecked Sendable`: all mutable state sits behind locks.
final class FakeNetworkReader: NetworkReading {
    private let script: OSAllocatedUnfairLock<[Result<NetworkSnapshot, any Error>]>
    private let includeWiFiLog = OSAllocatedUnfairLock<[Bool]>(initialState: [])

    init(_ results: [Result<NetworkSnapshot, any Error>]) {
        script = OSAllocatedUnfairLock(initialState: results)
    }

    /// The `includeWiFi` argument of every read so far.
    var includeWiFiRequests: [Bool] { includeWiFiLog.withLock { $0 } }

    /// How many reads have been attempted.
    var readCount: Int { includeWiFiRequests.count }

    func read(includeWiFi: Bool) throws -> NetworkSnapshot {
        includeWiFiLog.withLock { $0.append(includeWiFi) }
        let next = script.withLock { $0.isEmpty ? nil : $0.removeFirst() }
        guard let next else { throw ReadFailure() }
        return try next.get()
    }
}
