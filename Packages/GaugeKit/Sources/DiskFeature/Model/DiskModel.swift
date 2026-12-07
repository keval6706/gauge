import GaugeCore
import Observation
import SystemKit
import os

/// Observable disk state shared by the menu bar label and the detail view.
///
/// Each `sample()` reads the I/O counters and, when due, the volume list, both off the main
/// actor and concurrently, so a slow volume read never delays the rates. The first
/// activity sample is only a baseline, so `rates` stays `nil` until the second. Activity
/// and volumes keep separate statuses: one failing doesn't hide the other.
@MainActor
@Observable
public final class DiskModel {
    /// Shortest interval worth measuring; a snapshot taken sooner after the previous one
    /// (the dropdown's immediate sample right after a tick) is dropped.
    static let minimumInterval: Duration = .milliseconds(250)
    /// How often volumes are re-read while the dropdown is closed.
    static let volumeRefreshInterval: Duration = .seconds(30)

    /// Read and write rates over the last interval; `nil` until two samples succeed.
    public private(set) var rates: DiskRates?
    /// Recent rates, oldest first.
    public private(set) var rateHistory: RingBuffer<DiskRates>
    /// The listed volumes, startup first.
    public private(set) var volumes: [Volume] = []
    /// Recent used fractions of the startup volume, oldest first.
    public private(set) var usedHistory: RingBuffer<Double>
    /// Health of the I/O counters: `.stale` before the first read and after a failed one,
    /// `.unavailable` after repeated failures or if the very first read fails.
    public private(set) var activityStatus: SampleStatus = .stale
    /// Health of the volume list, by the same rule as ``activityStatus``.
    public private(set) var volumesStatus: SampleStatus = .stale
    /// Whether to re-read volumes on every sample (on while the dropdown is open) rather
    /// than every ``volumeRefreshInterval``.
    public var refreshesVolumesEveryTick = false

    /// The rates views should display: `nil` when activity is unavailable, so they show "—".
    var displayedRates: DiskRates? { activityStatus == .unavailable ? nil : rates }
    /// The startup volume views should display: `nil` when volumes are unavailable.
    var displayedStartupVolume: Volume? {
        volumesStatus == .unavailable ? nil : volumes.first(where: \.isStartup)
    }
    /// Loading until the first rates arrive; unavailable only after a failed read.
    var activityLoadState: LoadState { LoadState(status: activityStatus, hasData: displayedRates != nil) }
    /// Loading until the first volume list arrives; unavailable only after a failed read.
    var volumesLoadState: LoadState { LoadState(status: volumesStatus, hasData: !volumes.isEmpty) }

    @ObservationIgnored private let reader: any DiskReading
    @ObservationIgnored private let now: @Sendable () -> ContinuousClock.Instant
    @ObservationIgnored private var previousActivity: DiskActivitySnapshot?
    @ObservationIgnored private var volumesTimestamp: ContinuousClock.Instant?
    @ObservationIgnored private var lastVolumesRead: ContinuousClock.Instant?
    @ObservationIgnored private var volumesInvalidated = false
    @ObservationIgnored private var activityFailures = FailureCounter()
    @ObservationIgnored private var volumesFailures = FailureCounter()
    @ObservationIgnored private let logger = Log.logger(category: "disk")

    /// Creates a model reading from `reader`, keeping `historyCapacity` samples for the
    /// graphs. `now` decides when volumes are due; replace it only in tests.
    public init(
        reader: any DiskReading, historyCapacity: Int = 300,
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }
    ) {
        self.reader = reader
        self.now = now
        rateHistory = RingBuffer(capacity: historyCapacity)
        usedHistory = RingBuffer(capacity: historyCapacity)
    }

    /// Whether the volumes should be read now: on the first sample, when invalidated, on
    /// every tick while `everyTick` is on, and otherwise every ``volumeRefreshInterval``.
    static func volumesAreDue(
        lastRead: ContinuousClock.Instant?, now: ContinuousClock.Instant, everyTick: Bool, invalidated: Bool
    ) -> Bool {
        guard let lastRead else { return true }
        return everyTick || invalidated || now - lastRead >= volumeRefreshInterval
    }

    /// Forgets the previous activity snapshot, so the next sample is only a new baseline,
    /// and re-reads volumes on it. Call it when sampling resumes after a pause.
    public func reset() {
        previousActivity = nil
        activityFailures = FailureCounter()
        volumesInvalidated = true
    }

    /// Re-reads volumes on the next sample, for example after a mount or unmount.
    public func invalidateVolumes() {
        volumesInvalidated = true
    }

    /// Takes one sample and updates the published state.
    public func sample() async {
        let readsVolumes = Self.volumesAreDue(
            lastRead: lastVolumesRead, now: now(), everyTick: refreshesVolumesEveryTick,
            invalidated: volumesInvalidated)
        if readsVolumes {
            lastVolumesRead = now()
            volumesInvalidated = false
        }
        async let activityResult = Self.readActivity(from: reader)
        async let volumesResult = readsVolumes ? Self.readVolumes(from: reader) : nil
        recordActivity(await activityResult)
        if let result = await volumesResult {
            recordVolumes(result)
        }
        if let used = displayedStartupVolume?.usedFraction {
            usedHistory.append(used)
        }
    }

    /// Runs the (blocking) counter read on a background thread.
    private nonisolated static func readActivity(from reader: any DiskReading) async
        -> Result<DiskActivitySnapshot, any Error>
    {
        await Task.detached(priority: .utility) { Result { try reader.readActivity() } }.value
    }

    /// Runs the (possibly slow) volume read on a background thread.
    private nonisolated static func readVolumes(from reader: any DiskReading) async
        -> Result<VolumesSnapshot, any Error>?
    {
        await Task.detached(priority: .utility) { Result { try reader.readVolumes() } }.value
    }

    private func recordActivity(_ result: Result<DiskActivitySnapshot, any Error>) {
        switch result {
        case .success(let snapshot):
            if let previousActivity {
                // Out of order, or too soon after the previous read to measure: keep the old baseline.
                guard snapshot.timestamp - previousActivity.timestamp >= Self.minimumInterval else { return }
                if let rates = diskRates(from: previousActivity, to: snapshot) {
                    self.rates = rates
                    rateHistory.append(rates)
                }
            }
            previousActivity = snapshot
            setActivityStatus(activityFailures.success(), error: nil)
        case .failure(let error):
            setActivityStatus(activityFailures.failure(hasValue: previousActivity != nil), error: error)
        }
    }

    private func recordVolumes(_ result: Result<VolumesSnapshot, any Error>) {
        switch result {
        case .success(let snapshot):
            // A read that finished after a newer one must not overwrite it.
            if let volumesTimestamp, snapshot.timestamp < volumesTimestamp { return }
            volumesTimestamp = snapshot.timestamp
            volumes = snapshot.volumes
            setVolumesStatus(volumesFailures.success(), error: nil)
        case .failure(let error):
            // Retry on the next sample rather than waiting a whole refresh interval.
            volumesInvalidated = true
            setVolumesStatus(volumesFailures.failure(hasValue: volumesTimestamp != nil), error: error)
        }
    }

    /// Updates the activity status, logging only when it changes.
    private func setActivityStatus(_ status: SampleStatus, error: (any Error)?) {
        guard status != activityStatus else { return }
        activityStatus = status
        log(area: "Disk activity", status: status, error: error)
    }

    /// Updates the volumes status, logging only when it changes.
    private func setVolumesStatus(_ status: SampleStatus, error: (any Error)?) {
        guard status != volumesStatus else { return }
        volumesStatus = status
        log(area: "Volumes", status: status, error: error)
    }

    private func log(area: String, status: SampleStatus, error: (any Error)?) {
        if let error {
            logger.error(
                """
                \(area, privacy: .public) read failed, now \(String(describing: status), privacy: .public): \
                \(String(describing: error), privacy: .public)
                """
            )
        } else {
            logger.info("\(area, privacy: .public) readings available")
        }
    }
}
