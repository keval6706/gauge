import Foundation
import GaugeCore
@testable import HistoryKit

/// A minute-aligned wall time to start tests at.
let recorderTestStart: Int64 = 1_800_000_000

/// The series the recorder tests write.
let uploadKey = "network.upload"

/// One upload reading.
func upload(_ value: Double) -> [HistoryValue] { [HistoryValue(uploadKey, value)] }

/// The history database file in `directory`.
func historyFile(in directory: URL) -> URL { directory.appendingPathComponent(HistoryStore.fileName) }

/// Every stored point of `key` in `range`'s tier.
func storedPoints(_ store: any HistoryStoring, _ range: HistoryRange = .hour, key: String = uploadKey)
    async throws -> [HistoryPoint]
{
    try await store.points(seriesKeys: [key], range: range, from: .min, to: .max)[key] ?? []
}

@MainActor
extension HistoryRecorder {
    /// Records `count` ticks, `spacing` seconds apart, queueing `value` on `source` before each tick.
    /// The first tick happens at the clock's current time.
    func record(
        _ count: Int, source: FakeSource, clock: ManualClock, spacing: Int64 = 2, value: Double = 1
    ) async {
        for index in 0..<count {
            if index > 0 { clock.advance(by: spacing) }
            source.enqueue(upload(value))
            await tick()
        }
    }
}
