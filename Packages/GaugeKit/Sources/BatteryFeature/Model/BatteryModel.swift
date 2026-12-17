import GaugeCore
import Observation
import SystemKit
import os

/// Observable battery state shared by the menu bar label and the detail view.
///
/// Each `sample()` reads a new snapshot off the main actor. Unlike CPU there is no
/// baseline: the first successful read is shown right away.
@MainActor
@Observable
public final class BatteryModel {
    /// Consecutive failed reads after which data is reported as unavailable.
    static let failuresUntilUnavailable = 3

    /// The most recent successful snapshot.
    public private(set) var snapshot: BatterySnapshot?
    /// Recent charge fractions, oldest first.
    public private(set) var history: RingBuffer<Double>
    /// Health of the data: `.stale` before the first read and after a failed read,
    /// `.unavailable` after repeated failures or if the very first read fails.
    public private(set) var status: SampleStatus = .stale
    /// Counts successful samples, so history reports each one once.
    @ObservationIgnored public private(set) var sampleStamp = 0

    /// The snapshot views should display: `nil` when data is unavailable, so they show "—".
    var displayedSnapshot: BatterySnapshot? { status == .unavailable ? nil : snapshot }

    /// Keeps a sample from starting while another is still reading.
    @ObservationIgnored private var gate = SampleGate()
    @ObservationIgnored private let reader: any BatteryReading
    @ObservationIgnored private var consecutiveFailures = 0
    @ObservationIgnored private let logger = Log.logger(category: "battery")

    /// Creates a model reading from `reader`, keeping `historyCapacity` samples for the graph.
    public init(reader: any BatteryReading, historyCapacity: Int = 300) {
        self.reader = reader
        self.history = RingBuffer(capacity: historyCapacity)
    }

    /// Takes one sample and updates the published state.
    public func sample() async {
        guard gate.enter() else { return }
        repeat { await sampleOnce() } while gate.leave()
    }

    private func sampleOnce() async {
        switch await Self.read(from: reader) {
        case .success(let snapshot):
            record(snapshot)
        case .failure(let error):
            recordFailure(error)
        }
    }

    /// Runs the (blocking) read on a background thread so the main actor stays responsive.
    private nonisolated static func read(from reader: any BatteryReading) async -> Result<BatterySnapshot, any Error> {
        await Task.detached(priority: .utility) {
            Result { try reader.read() }
        }.value
    }

    private func record(_ snapshot: BatterySnapshot) {
        self.snapshot = snapshot
        history.append(snapshot.charge)
        sampleStamp += 1
        consecutiveFailures = 0
        if status != .ok {
            logger.info("Battery readings available")
        }
        status = .ok
    }

    /// Keeps the last good values, so the UI shows them as stale rather than blanking.
    /// Logs only when the status changes, not on every failing tick.
    private func recordFailure(_ error: any Error) {
        consecutiveFailures += 1
        let neverSucceeded = snapshot == nil
        let newStatus: SampleStatus =
            neverSucceeded || consecutiveFailures >= Self.failuresUntilUnavailable ? .unavailable : .stale
        if newStatus != status {
            logger.error(
                """
                Battery read failed, now \(String(describing: newStatus), privacy: .public): \
                \(String(describing: error), privacy: .public)
                """
            )
        }
        status = newStatus
    }
}
