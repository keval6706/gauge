import Foundation
import Testing

@testable import GaugeCore

@Suite struct HistoryRangeTests {
    @Test func tiersMatchTheSpec() {
        #expect(HistoryRange.allCases.map(\.rawValue) == [0, 1, 2, 3])
        #expect(HistoryRange.allCases.map(\.resolution) == [2, 60, 300, 1800])
        #expect(HistoryRange.allCases.map(\.retention) == [3600, 86_400, 604_800, 2_592_000])
        #expect(HistoryRange.allCases.map(\.gapThreshold) == [15, 180, 900, 5400])
        #expect(HistoryRange.hour.finer == nil)
        #expect(HistoryRange.day.finer == .hour)
        #expect(HistoryRange.month.finer == .week)
    }

    @Test func bucketStartFloorsToResolution() {
        #expect(HistoryRange.day.bucketStart(119) == 60)
        #expect(HistoryRange.day.bucketStart(120) == 120)
        #expect(HistoryRange.hour.bucketStart(-1) == -2)
    }

    @Test func titlesResolveFromTheCatalog() {
        let titles = HistoryRange.allCases.map { range in
            var title = range.title
            title.locale = Locale(identifier: "en")
            return String(localized: title)
        }
        #expect(titles == ["1 Hour", "24 Hours", "7 Days", "30 Days"])
    }
}
