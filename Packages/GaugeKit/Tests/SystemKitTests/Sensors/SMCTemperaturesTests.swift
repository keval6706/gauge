import Testing

@testable import SystemKit

@Suite struct SMCTemperaturesTests {
    @Test func onlyNumericTKeysAreTemperatures() throws {
        #expect(SMCTemperatures.isTemperatureKey(try #require(SMCKey("TB0T")), type: try #require(SMCKey("flt "))))
        #expect(SMCTemperatures.isTemperatureKey(try #require(SMCKey("TG0B")), type: try #require(SMCKey("ioft"))))
        #expect(!SMCTemperatures.isTemperatureKey(try #require(SMCKey("F0Ac")), type: try #require(SMCKey("flt "))))
        #expect(!SMCTemperatures.isTemperatureKey(try #require(SMCKey("TB0T")), type: try #require(SMCKey("ui8 "))))
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func temperatureKeysExistAndReadPlausibly() throws {
        let smc = try SMCConnection()
        let keys = try SMCTemperatures.discoverKeys(using: smc)
        #expect(!keys.isEmpty)
        #expect(SMCTemperatures.read(keys, using: smc).values.allSatisfy { (-20...150).contains($0) })
    }
}
