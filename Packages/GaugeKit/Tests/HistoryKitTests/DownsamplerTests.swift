import GaugeCore
import Testing

@testable import HistoryKit

@Suite struct DownsamplerTests {
    private func raw(_ time: Int64, _ value: Double) -> HistoryPoint {
        HistoryPoint(time: time, min: value, average: value, max: value, count: 1)
    }

    @Test func spikeSurvivesIntoThirtyMinuteTier() throws {
        let rows = (0..<900).map { index in raw(Int64(index) * 2, index == 437 ? 100 : 1) }
        let day = Downsampler.rollUp(rows, to: .day)
        let week = Downsampler.rollUp(day, to: .week)
        let month = Downsampler.rollUp(week, to: .month)
        #expect(day.count == 30)
        #expect(week.count == 6)
        let bucket = try #require(month.first)
        #expect(month.count == 1)
        #expect(bucket.time == 0)
        #expect(bucket.max == 100)
        #expect(bucket.min == 1)
        #expect(bucket.count == 900)
    }

    @Test func rollUpGroupsByCoarserBucket() {
        let rolled = Downsampler.rollUp([raw(0, 1), raw(30, 3), raw(60, 5), raw(90, 7)], to: .day)
        #expect(rolled.map(\.time) == [0, 60])
        #expect(rolled.map(\.average) == [2, 6])
        #expect(rolled.map(\.count) == [2, 2])
    }

    @Test func horizonsCascade() {
        let horizons = Downsampler.horizons(flushedThrough: 3_725)
        #expect(horizons[.day] == 3_720)
        #expect(horizons[.week] == 3_600)
        #expect(horizons[.month] == 3_600)
        #expect(horizons[.hour] == nil)
    }

    @Test func trimCutoffKeepsOneBucketOfMargin() {
        #expect(Downsampler.trimCutoff(for: .hour, now: 10_000) == 6_398)
        #expect(Downsampler.trimCutoff(for: .month, now: 3_000_000) == 3_000_000 - 2_592_000 - 1_800)
    }
}
