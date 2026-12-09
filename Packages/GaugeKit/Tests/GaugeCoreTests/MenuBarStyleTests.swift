import Testing

@testable import GaugeCore

@Suite struct MenuBarStyleTests {
    @Test func rawValuesStayStable() {
        #expect(
            MenuBarStyle.allCases.map(\.rawValue) == ["value", "labelValue", "graph", "ring", "bar", "histogram"]
        )
        #expect(MenuBarStyle(rawValue: "value") == .value)
        #expect(MenuBarStyle.allCases.filter(\.showsOptionalValue) == [.graph, .ring, .bar, .histogram])
    }
}
