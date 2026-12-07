import Testing

@testable import GaugeCore

@Suite struct HistoryFreshnessTests {
    @Test func sameStampIsFreshOnce() {
        var freshness = HistoryFreshness()
        let first = freshness.isFresh(1)
        let repeated = freshness.isFresh(1)
        let next = freshness.isFresh(2)
        #expect(first)
        #expect(!repeated)
        #expect(next)
    }
}
