import Testing

@testable import SystemKit

@Suite struct SmartBatteryTests {
    @Test func readsNestedBatteryDataWhenTopLevelLacksIt() {
        let props = SmartBattery.parse([
            "CycleCount": 175, "Voltage": 12165, "Amperage": 0,
            "BatteryData": ["DesignCapacity": 8579, "NominalChargeCapacity": 7623],
        ])
        #expect(props.cycleCount == 175)
        #expect(props.designCapacity == 8579)
        #expect(props.nominalChargeCapacity == 7623)
        #expect(props.voltageMillivolts == 12165)
        #expect(props.amperageMilliamps == 0)
        #expect(props.temperatureCelsius == nil)
    }

    @Test func topLevelWinsOverBatteryData() {
        let props = SmartBattery.parse(["DesignCapacity": 6000, "BatteryData": ["DesignCapacity": 8579]])
        #expect(props.designCapacity == 6000)
    }

    @Test func negativeAmperageStoredUnsigned() {
        // The registry stores negative currents as UInt64 two's complement.
        let props = SmartBattery.parse(["Amperage": UInt64(bitPattern: -1520)])
        #expect(props.amperageMilliamps == -1520)
    }

    @Test func plainNegativeAmperageIsKept() {
        #expect(SmartBattery.parse(["Amperage": -1520]).amperageMilliamps == -1520)
    }

    @Test func temperatureIsHundredthsOfDegree() throws {
        let celsius = try #require(SmartBattery.parse(["Temperature": 3051]).temperatureCelsius)
        #expect(abs(celsius - 30.51) < 0.001)
    }

    @Test func emptyPropertiesGiveNoValues() {
        #expect(
            SmartBattery.parse([:])
                == SmartBatteryProperties(
                    cycleCount: nil, designCapacity: nil, nominalChargeCapacity: nil, voltageMillivolts: nil,
                    amperageMilliamps: nil, temperatureCelsius: nil))
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware && PowerSources.internalBattery() != nil))
    func realBatteryIsPlausible() throws {
        let props = try SmartBattery.read()
        #expect((props.cycleCount ?? 0) >= 0)
        #expect((props.designCapacity ?? 0) > 0)
    }
}
