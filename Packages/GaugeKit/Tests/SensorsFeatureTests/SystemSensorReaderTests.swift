import Testing

@testable import SensorsFeature

@Suite struct SystemSensorReaderTests {
    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func readsPlausibleSensorsAndFans() throws {
        let reader = SystemSensorReader()
        let inventory = reader.inventory()
        #expect(inventory.hasTemperatures)
        let snapshot = try reader.read(includeAll: true)
        #expect(!snapshot.sensors.isEmpty)
        #expect(snapshot.sensors.allSatisfy { plausibleCelsius.contains($0.celsius) })
        #expect(snapshot.fans.count == inventory.fanCount)
        #expect(hottestSensor(snapshot.sensors) != nil)
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func closedReadsSkipNonHottestSMCKeys() throws {
        let reader = SystemSensorReader()
        let closed = try reader.read(includeAll: false)
        #expect(
            closed.sensors.filter { $0.source == .smc }.allSatisfy {
                SensorCategory.hottestCategories.contains($0.category)
            })
    }
}
