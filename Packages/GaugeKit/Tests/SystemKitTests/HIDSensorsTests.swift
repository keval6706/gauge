import Testing

@testable import SystemKit

@Suite struct HIDSensorsTests {
    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func hidTemperaturesArePlausible() {
        let t = HIDSensors.temperatures()
        #expect(!t.isEmpty)
        #expect(t.allSatisfy { (-20...150).contains($0.celsius) })
    }
}
