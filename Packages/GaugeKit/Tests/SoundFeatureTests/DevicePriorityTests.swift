import CoreAudio
import Foundation
import SystemKit
import Testing

@testable import SoundFeature

@MainActor
struct DevicePriorityTests {
    private func device(_ id: AudioObjectID, _ name: String, _ transport: AudioTransport) -> AudioDevice {
        AudioDevice(id: id, uid: "uid-\(id)", name: name, transport: transport, hasOutput: true, hasInput: false)
    }

    private var speakers: AudioDevice { device(1, "Speakers", .builtIn) }
    private var usb: AudioDevice { device(2, "USB DAC", .usb) }
    private var loopback: AudioDevice { device(3, "Loopback", .virtual) }
    private var airPods: AudioDevice { device(4, "AirPods", .bluetooth) }

    private func defaults(_ name: String = #function) throws -> UserDefaults {
        let defaults = try #require(UserDefaults(suiteName: "priority-\(name)"))
        defaults.removePersistentDomain(forName: "priority-\(name)")
        return defaults
    }

    @Test func theFirstListPutsTheCurrentThenBuiltInThenHardwareThenVirtual() {
        let list = DevicePriorityRules.initial([loopback, usb, speakers, airPods], currentUID: "uid-4")
        #expect(list.map(\.uid) == ["uid-4", "uid-1", "uid-2", "uid-3"])
    }

    @Test func aNewDeviceGoesOnTopIfMacOSSwitchedToItElseAboveVirtualOnes() {
        let list = DevicePriorityRules.initial([speakers, loopback], currentUID: "uid-1")
        #expect(DevicePriorityRules.placing(usb, in: list, switchedTo: true).map(\.uid) == ["uid-2", "uid-1", "uid-3"])
        #expect(
            DevicePriorityRules.placing(usb, in: list, switchedTo: false).map(\.uid) == ["uid-1", "uid-2", "uid-3"])
        let virtual = device(5, "Soundflower", .virtual)
        #expect(DevicePriorityRules.placing(virtual, in: list, switchedTo: false).last?.uid == "uid-5")
    }

    @Test func theChoiceIsTheFirstConnectedDevice() {
        let list = DevicePriorityRules.initial([usb, speakers], currentUID: "uid-2")
        #expect(DevicePriorityRules.choice(in: list, connected: ["uid-1", "uid-2"]) == "uid-2")
        #expect(DevicePriorityRules.choice(in: list, connected: ["uid-1"]) == "uid-1")
        #expect(DevicePriorityRules.choice(in: list, connected: []) == nil)
    }

    @Test func aFullListDropsUnpluggedDevicesFromTheEnd() {
        let many = (0..<70).map { PriorityEntry(uid: "d\($0)", name: "D", isVirtual: false) }
        let trimmed = DevicePriorityRules.trimmed(many, connected: ["d69"])
        #expect(trimmed.count == DevicePriorityRules.capacity)
        #expect(trimmed.contains { $0.uid == "d69" })
    }

    @Test func connectingADeviceSwitchesToTheFirstConnectedOne() async throws {
        var selected: [String] = []
        let priority = DevicePriorityModel(scope: .output, defaults: try defaults()) { selected.append($0) }
        priority.devicesRead([usb, speakers], currentUID: "uid-2")
        priority.isEnabled = true
        priority.move("uid-1", to: 0)
        try await Task.sleep(for: .milliseconds(400))
        #expect(selected == ["uid-1"])
    }

    @Test func pickingAnotherDeviceByHandStaysUntilDevicesChange() async throws {
        var selected: [String] = []
        let priority = DevicePriorityModel(scope: .output, defaults: try defaults()) { selected.append($0) }
        priority.devicesRead([speakers, usb], currentUID: "uid-1")
        priority.isEnabled = true
        try await Task.sleep(for: .milliseconds(400))
        priority.devicesRead([speakers, usb], currentUID: "uid-2")
        try await Task.sleep(for: .milliseconds(400))
        #expect(selected.isEmpty)
        priority.devicesRead([speakers], currentUID: "uid-1")
        priority.devicesRead([speakers, usb], currentUID: "uid-2")
        try await Task.sleep(for: .milliseconds(400))
        #expect(selected == ["uid-1"])
    }
}
