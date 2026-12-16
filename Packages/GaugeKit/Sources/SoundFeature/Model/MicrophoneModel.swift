import CoreAudio
import Foundation
import GaugeCore
import Observation
import SystemKit

/// What Mic Mute changed on one input device, so turning it off puts it back.
struct SavedInputState: Codable, Equatable, Sendable {
    /// The device's mute before, when Gauge muted it.
    var wasMuted: Bool?
    /// The device's input volume before, when Gauge set it to 0 because it has no mute.
    var volume: Float?
}

/// The input devices, the one in use and its level, and Mic Mute.
@MainActor
@Observable
final class MicrophoneModel {
    private static let logger = Log.logger(category: "sound")
    private static let observerKey = "input"
    private static let savedKey = "sound.micMute.saved"

    /// Devices that can record.
    private(set) var inputs: [AudioDevice] = []
    /// The input in use, nil with none.
    private(set) var current: AudioDevice?
    /// Its level, 0...1; nil without a level control.
    private(set) var volume: Float?
    /// Whether its level can be changed here.
    private(set) var canSetVolume = false
    /// Whether Mic Mute is on.
    private(set) var isMicMuted = false
    /// Inputs Mic Mute couldn't silence: they have neither a mute nor a level control.
    private(set) var unmutableInputs: [String] = []

    @ObservationIgnored private let hardware: any SoundHardware
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var observedInput: AudioObjectID?
    @ObservationIgnored private var isObserving = false
    /// What Mic Mute changed, by device uid.
    @ObservationIgnored private var saved: [String: SavedInputState]

    init(hardware: any SoundHardware, defaults: UserDefaults = .standard) {
        self.hardware = hardware
        self.defaults = defaults
        let data = defaults.data(forKey: Self.savedKey)
        let saved = data.flatMap { try? JSONDecoder().decode([String: SavedInputState].self, from: $0) }
        self.saved = saved ?? [:]
        isMicMuted = saved != nil
    }

    /// Reads the system and follows its changes until ``stop()``.
    func start() {
        isObserving = true
        observedInput = nil
        refresh()
    }

    /// Stops following changes.
    func stop() {
        isObserving = false
        observedInput = nil
        hardware.stopObserving(key: Self.observerKey)
    }

    /// Reads everything again. While Mic Mute is on, an input that appeared is muted too.
    func refresh() {
        let inputs = hardware.devices(.input)
        let defaultID = hardware.defaultDevice(.input)
        let current = defaultID.flatMap { id in inputs.first { $0.id == id } }
        self.inputs = inputs
        if isMicMuted { silence(inputs.filter { saved[$0.uid] == nil }) }
        self.current = current
        volume = current.flatMap { hardware.volume($0.id, scope: .input) }
        canSetVolume = current.map { hardware.canSetVolume($0.id, scope: .input) } ?? false
        if isObserving, defaultID != observedInput {
            observedInput = defaultID
            hardware.observe(key: Self.observerKey, device: defaultID, scope: .input) { [weak self] in
                self?.refresh()
            }
        }
    }

    /// Records from `device` from now on.
    func select(_ device: AudioDevice) {
        perform("switch input") { try hardware.setDefaultDevice(device.id, scope: .input) }
    }

    /// Sets the current input's level.
    func setVolume(_ volume: Float) {
        guard let current, canSetVolume else { return }
        perform("set input level") { try hardware.setVolume(volume, current.id, scope: .input) }
    }

    /// Turns Mic Mute on or off.
    func toggleMicMute() {
        if isMicMuted { unmute() } else { mute() }
        refresh()
    }

    private func mute() {
        saved = [:]
        unmutableInputs = []
        isMicMuted = true
        silence(hardware.devices(.input))
    }

    /// Mutes each of `devices` where it can, else sets its level to 0, remembering what it was.
    private func silence(_ devices: [AudioDevice]) {
        for device in devices {
            do {
                if hardware.canMute(device.id, scope: .input) {
                    saved[device.uid] = SavedInputState(wasMuted: hardware.isMuted(device.id, scope: .input))
                    try hardware.setMuted(true, device.id, scope: .input)
                } else if hardware.canSetVolume(device.id, scope: .input) {
                    saved[device.uid] = SavedInputState(volume: hardware.volume(device.id, scope: .input))
                    try hardware.setVolume(0, device.id, scope: .input)
                } else {
                    saved[device.uid] = SavedInputState()
                    unmutableInputs.append(device.name)
                }
            } catch {
                Self.logger.error("Couldn't mute an input: \(String(describing: error), privacy: .public)")
                unmutableInputs.append(device.name)
            }
        }
        save()
    }

    private func unmute() {
        for device in hardware.devices(.input) {
            guard let state = saved[device.uid] else { continue }
            do {
                if let wasMuted = state.wasMuted {
                    try hardware.setMuted(wasMuted, device.id, scope: .input)
                } else if let volume = state.volume {
                    try hardware.setVolume(volume, device.id, scope: .input)
                }
            } catch {
                Self.logger.error("Couldn't unmute an input: \(String(describing: error), privacy: .public)")
            }
        }
        saved = [:]
        unmutableInputs = []
        isMicMuted = false
        defaults.removeObject(forKey: Self.savedKey)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: Self.savedKey) }
    }

    private func perform(_ action: String, _ change: () throws -> Void) {
        do {
            try change()
        } catch {
            Self.logger.error("Couldn't \(action, privacy: .public): \(String(describing: error), privacy: .public)")
        }
        refresh()
    }
}
