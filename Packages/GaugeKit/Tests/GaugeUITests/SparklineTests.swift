import Testing

@testable import GaugeUI

@Suite struct SparklineTests {
    @Test func plottedClampsIntoRange() {
        let p = Sparkline.plotted(values: [-1, 0.5, 2], range: 0...1)
        #expect(
            p == [
                Sparkline.Point(index: 0, value: 0),
                Sparkline.Point(index: 1, value: 0.5),
                Sparkline.Point(index: 2, value: 1),
            ])
    }

    @Test func plottedHandlesEmptyAndNonFinite() {
        #expect(Sparkline.plotted(values: [], range: 0...1).isEmpty)
        let p = Sparkline.plotted(values: [0.2, .nan, 0.4], range: 0...1)
        #expect(p == [Sparkline.Point(index: 0, value: 0.2), Sparkline.Point(index: 2, value: 0.4)])
    }
}
