import CoreAudio
import Foundation
import GaugeCore
import Observation
import SystemKit

/// One priority list, for outputs or microphones: while on, when a device connects or
/// disconnects, the first connected device in the list becomes the one in use.
///
/// - Only connecting and disconnecting switch: picking another device by hand stays until the
///   next one comes or goes. The devices connected at launch are taken as they are.
/// - A device seen for the first time waits 2 seconds: if macOS switched to it, it goes to the
///   top, else above the virtual devices. While it waits, priority doesn't switch away from it.
/// - Unplugged devices stay in the list, remembered by name, until removed.
@MainActor
@Observable
final class DevicePriorityModel {
    private static let logger = Log.logger(category: "sound")
    /// How long a new device waits to see whether macOS switched to it.
    static let settleDelay: TimeInterval = 2
    /// How long a burst of device changes is merged for before switching.
    static let switchDelay: TimeInterval = 0.25

    /// Which side it is for.
    let scope: AudioScope
    /// The devices in order, first preferred.
    private(set) var entries: [PriorityEntry]
    /// The uids connected now.
    private(set) var connected: Set<String> = []
    /// The device in use now.
    private(set) var currentUID: String?
    /// Whether it switches devices.
    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: key("enabled"))
            if isEnabled { scheduleSwitch() }
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let select: @MainActor (String) throws -> Void
    @ObservationIgnored private var devices: [AudioDevice] = []
    @ObservationIgnored private var baseline: Set<String>?
    @ObservationIgnored private var settling: Set<String> = []
    @ObservationIgnored private var switchPending = false

    /// A list for `scope`; `select` makes the device with a uid the one in use.
    init(scope: AudioScope, defaults: UserDefaults = .standard, select: @escaping @MainActor (String) throws -> Void) {
        self.scope = scope
        self.defaults = defaults
        self.select = select
        let data = defaults.data(forKey: "sound.priority.\(scope == .output ? "output" : "input").list")
        entries = data.flatMap { try? JSONDecoder().decode([PriorityEntry].self, from: $0) } ?? []
        isEnabled = defaults.flag(
            forKey: "sound.priority.\(scope == .output ? "output" : "input").enabled", default: false)
    }

    /// The devices were read: notes what is connected and in use, places new devices, and
    /// switches if something connected or disconnected.
    func devicesRead(_ devices: [AudioDevice], currentUID: String?) {
        self.devices = devices
        self.currentUID = currentUID
        let now = Set(devices.map(\.uid))
        connected = now
        entries = DevicePriorityRules.renamed(entries, from: devices)
        guard let baseline else {
            self.baseline = now
            if entries.isEmpty { entries = DevicePriorityRules.initial(devices, currentUID: currentUID) }
            for device in devices where !entries.contains(where: { $0.uid == device.uid }) {
                entries = DevicePriorityRules.placing(device, in: entries, switchedTo: false)
            }
            save()
            return
        }
        guard now != baseline else { return }
        self.baseline = now
        let known = Set(entries.map(\.uid)).union(settling)
        for device in devices where !known.contains(device.uid) {
            settle(device)
        }
        scheduleSwitch()
    }

    /// Moves the device `uid` to `index`.
    func move(_ uid: String, to index: Int) {
        entries = MenuBarOrder.moving(uid, to: index, in: entries.map(\.uid)).compactMap { id in
            entries.first { $0.uid == id }
        }
        save()
        scheduleSwitch()
    }

    /// Forgets an unplugged device.
    func remove(_ uid: String) {
        guard !connected.contains(uid) else { return }
        entries.removeAll { $0.uid == uid }
        save()
    }

    private func settle(_ device: AudioDevice) {
        settling.insert(device.uid)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.settling.remove(device.uid)
                guard self.connected.contains(device.uid) else { return }
                let switchedTo = self.currentUID == device.uid
                self.entries = DevicePriorityRules.placing(device, in: self.entries, switchedTo: switchedTo)
                self.save()
                self.scheduleSwitch()
            }
        }
    }

    private func scheduleSwitch() {
        guard isEnabled, !switchPending else { return }
        switchPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.switchDelay) { [weak self] in
            MainActor.assumeIsolated {
                self?.switchPending = false
                self?.applyChoice()
            }
        }
    }

    private func applyChoice() {
        let isSettling = currentUID.map(settling.contains) ?? false
        guard isEnabled, !isSettling, let choice = DevicePriorityRules.choice(in: entries, connected: connected),
            choice != currentUID
        else { return }
        do {
            try select(choice)
        } catch {
            Self.logger.error("Couldn't switch to a preferred device: \(String(describing: error), privacy: .public)")
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: key("list")) }
    }

    private func key(_ name: String) -> String {
        "sound.priority.\(scope == .output ? "output" : "input").\(name)"
    }
}
