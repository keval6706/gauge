import Foundation
import Testing

@testable import SystemKit

@Suite struct AccessoryBatteriesTests {
    @Test func normalizesAddresses() {
        #expect(AccessoryBatteries.normalizedAddress("00-81-2A-9C-7C-07") == "00:81:2a:9c:7c:07")
        #expect(AccessoryBatteries.normalizedAddress("00:81:2A:9C:7C:07") == "00:81:2a:9c:7c:07")
    }

    @Test func readsABatteryFromRegistryProperties() {
        let battery = AccessoryBatteries.battery(from: [
            "BatteryPercent": 50, "DeviceAddress": "00-81-2a-9c-7c-07", "Product": "Magic Mouse",
        ])
        #expect(battery == HIDAccessoryBattery(address: "00:81:2a:9c:7c:07", product: "Magic Mouse", percent: 50))
    }

    /// The Magic Mouse reports an empty product name; the address still identifies it.
    @Test func emptyOrMissingProductIsEmpty() {
        let battery = AccessoryBatteries.battery(from: ["BatteryPercent": 50, "DeviceAddress": "00-81"])
        #expect(battery?.product == "")
    }

    @Test func servicesWithoutALevelOrAddressAreSkipped() {
        #expect(AccessoryBatteries.battery(from: ["DeviceAddress": "00-81", "Product": "Keyboard"]) == nil)
        #expect(AccessoryBatteries.battery(from: ["BatteryPercent": 80, "Product": "Internal"]) == nil)
        #expect(AccessoryBatteries.battery(from: ["BatteryPercent": 140, "DeviceAddress": "00-81"]) == nil)
    }

    @Test func readingNeverCrashes() {
        _ = AccessoryBatteries.read()
    }
}

@Suite struct BluetoothReportTests {
    @Test func returnsTheCommandsOutput() async throws {
        let data = try await BluetoothReport.run(
            executable: "/bin/echo", arguments: ["hello"], timeout: .seconds(5))
        #expect(String(bytes: data, encoding: .utf8) == "hello\n")
    }

    /// A Mac with many paired devices prints more than a pipe holds; reading must not stall.
    @Test func readsOutputLargerThanAPipeBuffer() async throws {
        let data = try await BluetoothReport.run(
            executable: "/bin/dd", arguments: ["if=/dev/zero", "bs=1024", "count=200"], timeout: .seconds(5))
        #expect(data.count == 200 * 1024)
    }

    /// A hung report must not hold up the reader: it is stopped and reported as an error.
    @Test func stopsACommandThatRunsTooLong() async {
        let started = ContinuousClock.now
        await #expect(throws: SystemKitError.self) {
            try await BluetoothReport.run(executable: "/bin/sleep", arguments: ["10"], timeout: .milliseconds(200))
        }
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    /// A command that ignores being asked to stop, with a child still holding its output,
    /// is given up on rather than waited for.
    @Test func givesUpOnACommandThatIgnoresStopping() async {
        let started = ContinuousClock.now
        await #expect(throws: SystemKitError.self) {
            try await BluetoothReport.run(
                executable: "/bin/sh", arguments: ["-c", "trap '' TERM; sleep 30"], timeout: .milliseconds(200))
        }
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    /// Cancelling the caller stops the command at once instead of waiting for it or the
    /// time limit, so a closed dropdown leaves no nettop behind.
    @Test func cancellingStopsTheCommand() async {
        let started = ContinuousClock.now
        let run = Task {
            try await BluetoothReport.run(executable: "/bin/sleep", arguments: ["10"], timeout: .seconds(30))
        }
        try? await Task.sleep(for: .milliseconds(200))
        run.cancel()
        await #expect(throws: CancellationError.self) { try await run.value }
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    @Test func aFailingCommandThrows() async {
        await #expect(throws: SystemKitError.self) {
            try await BluetoothReport.run(executable: "/usr/bin/false", arguments: [], timeout: .seconds(5))
        }
    }
}
