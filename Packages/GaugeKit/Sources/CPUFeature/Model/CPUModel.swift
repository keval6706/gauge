import GaugeCore
import Observation
import os

/// Observable CPU state shared by the menu bar label and the detail view.
///
/// Each `sample()` reads a new snapshot off the main actor and compares it with the
/// previous one. The first successful sample is only a baseline, so `load` stays `nil`
/// until the second.
@MainActor
@Observable
public final class CPUModel {
    /// How many processes the detail view lists.
    static let processLimit = 5
    /// Consecutive failed reads after which data is reported as unavailable.
    static let failuresUntilUnavailable = 3

    /// Load over the most recent sampling interval; `nil` until two samples succeed.
    public private(set) var load: CPULoad?
    /// Recent total-load fractions, oldest first.
    public private(set) var history: RingBuffer<Double>
    /// Busiest processes over the last interval; empty unless `includeProcesses` is on.
    public private(set) var topProcesses: [ProcessUsage] = []
    /// Health of the data: `.stale` before the first read and after a failed read,
    /// `.unavailable` after repeated failures or if the very first read fails.
    public private(set) var status: SampleStatus = .stale
    /// Whether to also sample per-process CPU time (more expensive; on while the detail view is open).
    public var includeProcesses = false

    /// The load views should display: `nil` when data is unavailable, so they show "—".
    var displayedLoad: CPULoad? { status == .unavailable ? nil : load }

    @ObservationIgnored private let reader: any CPUReading
    @ObservationIgnored private var previous: CPUSnapshot?
    @ObservationIgnored private var consecutiveFailures = 0
    @ObservationIgnored private let logger = Logger(subsystem: "io.github.OWNER.gauge", category: "cpu")

    /// Creates a model reading from `reader`, keeping `historyCapacity` samples for the graph.
    public init(reader: any CPUReading, historyCapacity: Int = 300) {
        self.reader = reader
        self.history = RingBuffer(capacity: historyCapacity)
    }

    /// Takes one sample and updates the published state.
    public func sample() async {
        switch await Self.read(from: reader, includeProcesses: includeProcesses) {
        case .success(let snapshot):
            record(snapshot)
        case .failure(let error):
            recordFailure(error)
        }
    }

    /// Runs the (blocking) read on a background thread so the main actor stays responsive.
    private nonisolated static func read(
        from reader: any CPUReading, includeProcesses: Bool
    ) async -> Result<CPUSnapshot, any Error> {
        await Task.detached(priority: .utility) {
            Result { try reader.read(includeProcesses: includeProcesses) }
        }.value
    }

    private func record(_ snapshot: CPUSnapshot) {
        if let previous {
            let usage = cpuUsage(from: previous, to: snapshot, processLimit: Self.processLimit)
            load = usage.load
            history.append(usage.load.total)
            topProcesses = usage.processes
        }
        previous = snapshot
        consecutiveFailures = 0
        status = .ok
    }

    /// Keeps the last good values, so the UI shows them as stale rather than blanking.
    private func recordFailure(_ error: any Error) {
        consecutiveFailures += 1
        logger.error("CPU read failed (\(self.consecutiveFailures) in a row): \(String(describing: error))")
        let neverSucceeded = previous == nil
        status = neverSucceeded || consecutiveFailures >= Self.failuresUntilUnavailable ? .unavailable : .stale
    }
}
