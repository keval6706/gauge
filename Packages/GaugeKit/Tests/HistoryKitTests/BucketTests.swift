import GaugeCore
import Testing

@testable import HistoryKit

@Suite struct BucketTests {
    @Test func foldTracksMinMaxAndMean() {
        var bucket = Bucket(1)
        bucket.fold(3)
        bucket.fold(2)
        #expect(bucket.min == 1)
        #expect(bucket.max == 3)
        #expect(bucket.average == 2)
        #expect(bucket.count == 3)
    }

    @Test func mergeWeightsMeanByCount() {
        let heavy = Bucket(HistoryPoint(time: 0, min: 1, average: 1, max: 1, count: 9))
        let merged = Bucket(10).merged(with: heavy)
        #expect(abs(merged.average - 1.9) < 1e-9)
        #expect(merged.count == 10)
        #expect(merged.min == 1)
        #expect(merged.max == 10)
    }

    @Test func pointRoundTripsThroughBucket() {
        let point = HistoryPoint(time: 60, min: 1, average: 2.5, max: 4, count: 4)
        #expect(Bucket(point).point(at: 60) == point)
    }
}
