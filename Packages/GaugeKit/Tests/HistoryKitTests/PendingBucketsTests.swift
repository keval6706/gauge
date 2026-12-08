import GaugeCore
import Testing

@testable import HistoryKit

@Suite struct PendingBucketsTests {
    @Test func foldsOneSecondTicksIntoTwoSecondBuckets() {
        var pending = PendingBuckets()
        pending.add([HistoryValue("network.upload", 1)], at: 100)
        pending.add([HistoryValue("network.upload", 3)], at: 101)
        let drained = pending.drain(through: 101)
        let expected = HistoryPoint(time: 100, min: 1, average: 2, max: 3, count: 2)
        #expect(drained == [SeriesBucket(seriesKey: "network.upload", point: expected)])
    }

    @Test func drainResetsTheOpenBucket() {
        var pending = PendingBuckets()
        pending.add([HistoryValue("network.upload", 1)], at: 100)
        _ = pending.drain(through: 100)
        #expect(pending.drain(through: 100) == [])
        #expect(pending.isEmpty)
    }

    @Test func nonFiniteValuesAreDropped() {
        var pending = PendingBuckets()
        pending.add([HistoryValue("network.upload", .nan), HistoryValue("network.upload", .infinity)], at: 100)
        #expect(pending.isEmpty)
        #expect(pending.drain(through: 100) == [])
    }

    @Test func drainKeepsBucketsAfterTheTime() {
        var pending = PendingBuckets()
        pending.add([HistoryValue("cpu.total", 1)], at: 100)
        pending.add([HistoryValue("cpu.total", 2)], at: 110)
        #expect(pending.drain(through: 105).map(\.point.time) == [100])
        #expect(pending.oldestStart == 110)
    }

    @Test func dropOlderAndNewerTrimTheEnds() {
        var pending = PendingBuckets()
        for time in stride(from: Int64(100), through: 120, by: 2) {
            pending.add([HistoryValue("cpu.total", 1)], at: time)
        }
        pending.dropOlder(than: 104)
        pending.dropNewer(than: 116)
        #expect(pending.oldestStart == 104)
        #expect(pending.newestStart == 116)
        pending.removeAll()
        #expect(pending.isEmpty)
    }

    @Test func keepNewestDropsTheOldestBucketStartsAcrossSeries() {
        var pending = PendingBuckets()
        for time in stride(from: Int64(100), through: 120, by: 2) {
            pending.add([HistoryValue("cpu.total", 1)], at: time)
        }
        pending.add([HistoryValue("net.up", 1)], at: 100)
        pending.keepNewest(4)
        #expect(pending.oldestStart == 114)
        #expect(pending.newestStart == 120)
        pending.keepNewest(4)
        #expect(pending.oldestStart == 114)
    }

    @Test func restoredBucketsMergeWithNewOnes() {
        var pending = PendingBuckets()
        pending.add([HistoryValue("cpu.total", 4)], at: 100)
        let drained = pending.drain(through: 100)
        pending.add([HistoryValue("cpu.total", 0)], at: 101)
        pending.restore(drained)
        #expect(
            pending.drain(through: 101).map(\.point) == [HistoryPoint(time: 100, min: 0, average: 2, max: 4, count: 2)]
        )
    }
}
