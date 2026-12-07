import Testing

@testable import SystemKit

@Suite struct PowerSourcesTests {
    /// An internal battery description as IOPS reports it, with `overrides` replacing keys.
    private func description(_ overrides: [String: Any] = [:]) -> [String: Any] {
        let base: [String: Any] = [
            "Type": "InternalBattery", "Is Present": true, "Current Capacity": 80, "Max Capacity": 100,
            "Power Source State": "AC Power", "Is Charging": false, "Is Charged": false,
            "Time to Empty": 0, "Time to Full Charge": 0,
        ]
        return base.merging(overrides) { _, new in new }
    }

    @Test func parsesInternalBatteryOnACNotCharging() {
        let status = PowerSources.parseBattery(description())
        #expect(
            status
                == PowerSourceStatus(
                    currentCapacity: 80, maxCapacity: 100, isOnACPower: true, isCharging: false, isCharged: false,
                    minutesToEmpty: 0, minutesToFull: 0, healthCondition: nil))
    }

    @Test func parsesBatteryPower() {
        let status = PowerSources.parseBattery(
            description(["Power Source State": "Battery Power", "Time to Empty": 192]))
        #expect(status?.isOnACPower == false)
        #expect(status?.minutesToEmpty == 192)
    }

    @Test func calculatingTimeIsNil() {
        let status = PowerSources.parseBattery(description(["Time to Empty": -1, "Time to Full Charge": -1]))
        #expect(status?.minutesToEmpty == nil)
        #expect(status?.minutesToFull == nil)
    }

    @Test func ignoresNonInternalAndAbsentSources() {
        #expect(PowerSources.parseBattery(description(["Type": "UPS"])) == nil)
        #expect(PowerSources.parseBattery(description(["Is Present": false])) == nil)
    }

    @Test func keepsHealthCondition() {
        let status = PowerSources.parseBattery(description(["BatteryHealthCondition": "Check Battery"]))
        #expect(status?.healthCondition == "Check Battery")
    }

    @Test func parsesAdapter() {
        let adapter = PowerSources.parseAdapter(["Watts": 140, "Name": "140W USB-C Power Adapter"])
        #expect(adapter == PowerAdapterDetails(watts: 140, name: "140W USB-C Power Adapter"))
        #expect(PowerSources.parseAdapter([:]) == PowerAdapterDetails(watts: nil, name: nil))
    }

    /// Not tagged `.hardware`: IOPS answers on VMs too, just without a battery.
    @Test func internalBatteryIsNilOrPlausible() {
        guard let status = PowerSources.internalBattery() else { return }
        #expect((0...100).contains(status.currentCapacity))
        #expect(status.maxCapacity > 0)
    }
}
