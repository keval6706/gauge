import Testing

@testable import GaugeUI

@Suite struct HistoryBarsTests {
    @Test func keepsTheNewestSamplesAsFractionsOfTheRange() {
        let heights = HistoryBars.heights(values: [0.1, 0.2, 50, 100], range: 0...100, count: 2)
        #expect(heights == [0.5, 1])
    }

    @Test func clampsAndZeroesUnplottableSamples() {
        let heights = HistoryBars.heights(values: [-5, .nan, 200, .infinity], range: 0...100, count: 4)
        #expect(heights == [0, 0, 1, 0])
    }

    @Test func fewerSamplesThanBarsLeaveTheLeftEmpty() {
        #expect(HistoryBars.heights(values: [1], range: 0...1, count: 3) == [1])
        #expect(HistoryBars.heights(values: [], range: 0...1, count: 3).isEmpty)
    }

    @Test func emptyRangeDrawsNoHeight() {
        #expect(HistoryBars.heights(values: [3, 4], range: 2...2, count: 2) == [0, 0])
    }

    @Test(arguments: [("CPU", "CPU"), ("Memory", "MEM"), ("Fans", "FAN"), ("ab", "AB"), ("", "")])
    func stackedCaptionIsTheFirstThreeLettersInCapitals(caption: String, expected: String) {
        #expect(HistoryBars.tag(caption) == expected)
    }
}
