import Foundation
import SystemKit

/// A device in a priority list, remembered while it is unplugged.
struct PriorityEntry: Codable, Equatable, Sendable, Identifiable {
    /// The device's persistent uid.
    let uid: String
    /// Its name when last seen.
    var name: String
    /// Whether it is virtual or an aggregate, ranked below real devices when it first appears.
    var isVirtual: Bool

    var id: String { uid }

    init(uid: String, name: String, isVirtual: Bool) {
        self.uid = uid
        self.name = name
        self.isVirtual = isVirtual
    }

    /// Reads a saved entry; a missing name or kind takes a default, so a save from another
    /// version still reads.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        uid = try container.decode(String.self, forKey: .uid)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? uid
        isVirtual = try container.decodeIfPresent(Bool.self, forKey: .isVirtual) ?? false
    }
}

/// Device priority's decisions, with no devices and no system calls.
enum DevicePriorityRules {
    /// The most devices a list remembers; the oldest unplugged ones go first past it.
    static let capacity = 64

    /// Whether `device` is virtual or an aggregate rather than hardware.
    static func isVirtual(_ device: AudioDevice) -> Bool {
        device.transport == .virtual || device.transport == .aggregate
    }

    /// The first list, from what is connected: the device in use, then built-in ones, then other
    /// hardware, then virtual devices.
    static func initial(_ devices: [AudioDevice], currentUID: String?) -> [PriorityEntry] {
        func rank(_ device: AudioDevice) -> Int {
            if device.uid == currentUID { return 0 }
            if device.transport == .builtIn { return 1 }
            return isVirtual(device) ? 3 : 2
        }
        return devices.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map { entry($0.element) }
    }

    /// `list` with a newly seen `device` placed: at the top if macOS switched to it (the user
    /// just connected what they want), else above the first virtual device (a virtual device
    /// goes last).
    static func placing(_ device: AudioDevice, in list: [PriorityEntry], switchedTo: Bool) -> [PriorityEntry] {
        var list = list.filter { $0.uid != device.uid }
        let newEntry = entry(device)
        if switchedTo {
            list.insert(newEntry, at: 0)
        } else if newEntry.isVirtual {
            list.append(newEntry)
        } else {
            list.insert(newEntry, at: list.firstIndex(where: \.isVirtual) ?? list.endIndex)
        }
        return trimmed(list, connected: [device.uid])
    }

    /// The device to use: the first connected one in `list`, or nil to leave macOS's choice.
    static func choice(in list: [PriorityEntry], connected: Set<String>) -> String? {
        list.first { connected.contains($0.uid) }?.uid
    }

    /// `list` with names brought up to date from `devices`.
    static func renamed(_ list: [PriorityEntry], from devices: [AudioDevice]) -> [PriorityEntry] {
        let names = Dictionary(devices.map { ($0.uid, $0.name) }, uniquingKeysWith: { first, _ in first })
        return list.map { entry in
            var entry = entry
            entry.name = names[entry.uid] ?? entry.name
            return entry
        }
    }

    /// `list` cut to ``capacity``, dropping unplugged devices from the end first.
    static func trimmed(_ list: [PriorityEntry], connected: Set<String>) -> [PriorityEntry] {
        var list = list
        while list.count > capacity, let last = list.lastIndex(where: { !connected.contains($0.uid) }) {
            list.remove(at: last)
        }
        return Array(list.prefix(capacity))
    }

    private static func entry(_ device: AudioDevice) -> PriorityEntry {
        PriorityEntry(uid: device.uid, name: device.name, isVirtual: isVirtual(device))
    }
}
