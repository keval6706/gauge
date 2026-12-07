import Testing

@testable import GaugeCore

@Suite struct HistorySegmentsTests {
    private func point(_ time: Int64) -> HistoryPoint {
        HistoryPoint(time: time, min: 0, average: 0, max: 0, count: 1)
    }

    @Test func contiguousPointsStayInOneSegment() {
        let segments = HistorySegments.split([0, 2, 4].map(point), gapThreshold: 15)
        #expect(segments.map(\.count) == [3])
    }

    @Test func fiveSecondTicksDoNotSplitSegments() {
        let segments = HistorySegments.split(
            [0, 6, 12, 18].map(point), gapThreshold: HistoryRange.hour.gapThreshold)
        #expect(segments.count == 1)
    }

    @Test func sleepGapSplitsSegments() {
        let segments = HistorySegments.split([0, 2, 1_202, 1_204].map(point), gapThreshold: 15)
        #expect(segments.map(\.count) == [2, 2])
    }

    @Test func emptyInputGivesNoSegments() {
        #expect(HistorySegments.split([], gapThreshold: 15).isEmpty)
    }
}
