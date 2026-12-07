import Testing

@testable import SensorsFeature
@testable import SystemKit

@Suite struct SensorAggregationTests {
    private let labeller = SensorLabeller(table: testTable, model: nil)

    private func sensor(_ label: String, _ category: SensorCategory, _ celsius: Double) -> Sensor {
        Sensor(id: "hid:\(label)", rawKey: label, source: .hid, label: label, category: category, celsius: celsius)
    }

    @Test func duplicateHIDNamesMergeToHottest() {
        // PMU and PMU2 both publish "PMU tdie6".
        let s = makeSensors(
            hid: [.init(name: "PMU tdie6", celsius: 51.35), .init(name: "PMU tdie6", celsius: 51.45)], smc: [:],
            labeller: labeller)
        #expect(s.map(\.id) == ["hid:PMU tdie6"])
        #expect(s.first?.celsius == 51.45)
        #expect(s.first?.label == "CPU Die 6")
        #expect(s.first?.rawKey == "PMU tdie6")
    }

    @Test func smcAndHIDSensorsCombineAndIgnoredOnesAreDropped() {
        let s = makeSensors(
            hid: [.init(name: "PMU tcal", celsius: 50)], smc: ["TB0T": 34.5], labeller: labeller)
        let battery = Sensor(
            id: "smc:TB0T", rawKey: "TB0T", source: .smc, label: "Battery 1", category: .battery, celsius: 34.5)
        #expect(s == [battery])
    }

    @Test func implausibleReadingsAreDropped() {
        let values = [0, -5, 151, .nan, .infinity, 1, 150]
        let hid = values.enumerated().map { HIDTemperatureSensor(name: "PMU tdie\($0.offset)", celsius: $0.element) }
        let s = makeSensors(hid: hid, smc: ["TB0T": 151, "TB1T": 40], labeller: labeller)
        #expect(Set(s.map(\.celsius)) == [1, 150, 40])
        #expect(s.allSatisfy { plausibleCelsius.contains($0.celsius) })
    }

    @Test func sensorsSortByCategoryThenNaturalLabel() {
        let s = makeSensors(
            hid: [
                .init(name: "als-temp", celsius: 30), .init(name: "PMU tdie10", celsius: 50),
                .init(name: "gas gauge battery", celsius: 33), .init(name: "PMU tdie2", celsius: 51),
            ], smc: [:], labeller: labeller)
        #expect(s.map(\.label) == ["CPU Die 2", "CPU Die 10", "Battery", "als-temp"])
    }

    @Test func hottestConsidersOnlyCPUGPUSoC() {
        let battery = sensor("Battery", .battery, 60)
        let cpu = sensor("CPU Die 1", .cpu, 50)
        #expect(hottestSensor([battery, cpu]) == cpu)
        #expect(hottestSensor([battery]) == nil)
        let gpu = sensor("GPU 1", .gpu, 55)
        #expect(hottestSensor([battery, cpu, gpu]) == gpu)
    }

    @Test func groupsAverageAndSkipHiddenAndOther() {
        let sensors = [
            sensor("CPU Die 1", .cpu, 50), sensor("CPU Die 2", .cpu, 54), sensor("Battery", .battery, 33),
            sensor("als-temp", .other, 30),
        ]
        #expect(
            sensorGroups(sensors, hidden: [])
                == [
                    SensorGroup(category: .cpu, averageCelsius: 52, count: 2),
                    SensorGroup(category: .battery, averageCelsius: 33, count: 1),
                ])
        #expect(
            sensorGroups(sensors, hidden: [.battery]) == [SensorGroup(category: .cpu, averageCelsius: 52, count: 2)])
        #expect(sensorGroups([], hidden: []).isEmpty)
    }

    @Test func fanFractionClampsAndRejectsEmptyRange() {
        #expect(fanFraction(FanReading(index: 0, rpm: 3563.5, minimumRPM: 1350, maximumRPM: 5777)) == 0.5)
        #expect(fanFraction(FanReading(index: 0, rpm: 0, minimumRPM: 1350, maximumRPM: 5777)) == 0)  // stopped fan
        #expect(fanFraction(FanReading(index: 0, rpm: 7000, minimumRPM: 1350, maximumRPM: 5777)) == 1)
        #expect(fanFraction(FanReading(index: 0, rpm: 1000, minimumRPM: 2000, maximumRPM: 2000)) == nil)
        #expect(fanFraction(FanReading(index: 0, rpm: .nan, minimumRPM: 1350, maximumRPM: 5777)) == nil)
    }

    @Test func fastestFanHasTheHighestRPM() {
        let slow = FanReading(index: 0, rpm: 2000, minimumRPM: 1350, maximumRPM: 5777)
        let quick = FanReading(index: 1, rpm: 4000, minimumRPM: 1350, maximumRPM: 5777)
        #expect(fastestFan([slow, quick]) == quick)
        #expect(fastestFan([]) == nil)
    }

    @Test func smcKeysWhileClosedAreOnlyHottestCategories() {
        let discovered = ["TB0T", "Tp01", "TCMz"]
        #expect(smcKeysToRead(discovered: discovered, labeller: labeller, includeAll: false) == ["Tp01"])
        #expect(smcKeysToRead(discovered: discovered, labeller: labeller, includeAll: true) == discovered)
        let known = SensorLabeller(table: testTable, model: "Mac16,5")
        #expect(smcKeysToRead(discovered: discovered, labeller: known, includeAll: true) == ["TB0T", "Tp01"])
    }
}
