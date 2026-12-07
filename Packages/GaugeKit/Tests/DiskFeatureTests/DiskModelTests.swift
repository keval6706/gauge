import GaugeCore
import SystemKit
import Testing

@testable import DiskFeature

private let idle = [drive(1, read: 0, written: 0)]
private let busy = [drive(1, read: 6_000_000, written: 1_000_000)]

@Suite @MainActor struct DiskModelTests {
    private let clock = TestClock()

    private func model(_ reader: FakeDiskReader) -> DiskModel {
        DiskModel(reader: reader, now: { [clock] in clock.now })
    }

    @Test func firstActivitySampleIsBaselineSecondProducesRates() async {
        let model = model(FakeDiskReader(activity: [.success(activity(idle, at: 0)), .success(activity(busy, at: 2))]))
        await model.sample()
        #expect(model.rates == nil)
        await model.sample()
        #expect(model.rates == DiskRates(readBytesPerSecond: 3_000_000, writeBytesPerSecond: 500_000))
        #expect(model.rateHistory.count == 1)
        #expect(model.activityStatus == .ok)
    }

    @Test func volumesAreReadOnTheFirstSampleThenEvery30Seconds() async {
        let reader = FakeDiskReader(volumes: [
            .success(volumes([startup()], at: 0)), .success(volumes([startup()], at: 31)),
        ])
        let model = model(reader)
        await model.sample()
        clock.advance(by: .seconds(2))
        await model.sample()
        #expect(reader.volumesReadCount == 1)
        clock.advance(by: .seconds(29))
        await model.sample()
        #expect(reader.volumesReadCount == 2)
    }

    @Test func volumesAreDueRules() {
        let t0 = origin
        #expect(DiskModel.volumesAreDue(lastRead: nil, now: t0, everyTick: false, invalidated: false))
        #expect(!DiskModel.volumesAreDue(lastRead: t0, now: t0 + .seconds(29), everyTick: false, invalidated: false))
        #expect(DiskModel.volumesAreDue(lastRead: t0, now: t0 + .seconds(30), everyTick: false, invalidated: false))
        #expect(DiskModel.volumesAreDue(lastRead: t0, now: t0 + .seconds(1), everyTick: true, invalidated: false))
        #expect(DiskModel.volumesAreDue(lastRead: t0, now: t0 + .seconds(1), everyTick: false, invalidated: true))
    }

    @Test func invalidateVolumesReadsThemOnTheNextSample() async {
        let reader = FakeDiskReader(volumes: [
            .success(volumes([startup()], at: 0)), .success(volumes([startup()], at: 2)),
        ])
        let model = model(reader)
        await model.sample()
        model.invalidateVolumes()
        clock.advance(by: .seconds(2))
        await model.sample()
        #expect(reader.volumesReadCount == 2)
        clock.advance(by: .seconds(2))
        await model.sample()
        #expect(reader.volumesReadCount == 2)
    }

    @Test func activityFailureMarksStaleThenUnavailableWhileVolumesStayOK() async {
        let reader = FakeDiskReader(
            activity: [.success(activity(idle, at: 0)), .failure(ReadFailure())],
            volumes: [.success(volumes([startup()], at: 0))])
        let model = model(reader)
        await model.sample()
        await model.sample()
        #expect(model.activityStatus == .stale)
        await model.sample()
        #expect(model.activityStatus == .stale)
        await model.sample()
        #expect(model.activityStatus == .unavailable)
        #expect(model.displayedRates == nil)
        #expect(model.volumesStatus == .ok)
        #expect(model.displayedStartupVolume == startup())
    }

    @Test func volumeFailureKeepsTheLastVolumesAsStale() async {
        let reader = FakeDiskReader(volumes: [.success(volumes([startup()], at: 0))])
        let model = model(reader)
        model.refreshesVolumesEveryTick = true
        await model.sample()
        await model.sample()
        #expect(model.volumes == [startup()])
        #expect(model.volumesStatus == .stale)
        #expect(model.displayedStartupVolume == startup())
        await model.sample()
        await model.sample()
        #expect(model.volumesStatus == .unavailable)
        #expect(model.displayedStartupVolume == nil)
    }

    @Test func failedVolumeReadIsRetriedOnTheNextSample() async {
        let reader = FakeDiskReader(volumes: [.failure(ReadFailure()), .success(volumes([startup()], at: 1))])
        let model = model(reader)
        await model.sample()
        clock.advance(by: .seconds(1))
        await model.sample()
        #expect(reader.volumesReadCount == 2)
        #expect(model.volumesStatus == .ok)
    }

    @Test func failureBeforeAnySuccessIsUnavailable() async {
        let model = model(FakeDiskReader())
        await model.sample()
        #expect(model.activityStatus == .unavailable)
        #expect(model.volumesStatus == .unavailable)
    }

    @Test func outOfOrderVolumesSnapshotIsIgnored() async {
        let newer = [startup(used: 0.5)]
        let reader = FakeDiskReader(
            volumes: [.success(volumes(newer, at: 5)), .success(volumes([startup(used: 0.9)], at: 1))])
        let model = model(reader)
        model.refreshesVolumesEveryTick = true
        await model.sample()
        await model.sample()
        #expect(model.volumes == newer)
    }

    @Test func activityCloserThanMinimumIntervalIsIgnored() async {
        let model = model(
            FakeDiskReader(activity: [
                .success(activity(idle, at: 0)), .success(activity(busy, at: .milliseconds(100))),
            ]))
        await model.sample()
        await model.sample()
        #expect(model.rates == nil)
    }

    @Test func usedHistoryFollowsTheStartupVolume() async {
        let model = model(FakeDiskReader(volumes: [.success(volumes([startup(used: 0.75)], at: 0))]))
        await model.sample()
        await model.sample()
        #expect(model.usedHistory.elements == [0.75, 0.75])
    }

    @Test func resetMakesTheNextActivitySampleABaselineAndRereadsVolumes() async {
        let reader = FakeDiskReader(
            activity: [
                .success(activity(idle, at: 0)), .success(activity(busy, at: 2)), .success(activity(idle, at: 4)),
            ],
            volumes: [.success(volumes([startup()], at: 0)), .success(volumes([startup()], at: 4))])
        let model = model(reader)
        await model.sample()
        await model.sample()
        #expect(model.rateHistory.count == 1)
        model.reset()
        await model.sample()
        #expect(model.rateHistory.count == 1)
        #expect(reader.volumesReadCount == 2)
    }

    @Test func loadStatesDistinguishLoadingFromUnavailable() async {
        let loading = model(FakeDiskReader())
        #expect(loading.activityLoadState == .loading && loading.volumesLoadState == .loading)
        await loading.sample()
        #expect(loading.activityLoadState == .unavailable && loading.volumesLoadState == .unavailable)

        let ready = model(
            FakeDiskReader(
                activity: [.success(activity(idle, at: 0)), .success(activity(busy, at: 2))],
                volumes: [.success(volumes([startup()], at: 0))]))
        await ready.sample()
        #expect(ready.activityLoadState == .loading && ready.volumesLoadState == .ready)
        await ready.sample()
        #expect(ready.activityLoadState == .ready)
    }
}
