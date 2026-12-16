import CoreAudio
import GaugeCore
import Observation
import SystemKit

/// The outputs, the one in use and its volume and mute. Updated when Core Audio reports a
/// change rather than on a timer, so the volume keys and System Settings show up at once.
@MainActor
@Observable
final class SoundModel {
    private static let logger = Log.logger(category: "sound")

    /// Devices that can play.
    private(set) var outputs: [AudioDevice] = []
    /// The output in use, nil with none.
    private(set) var current: AudioDevice?
    /// Its volume, 0...1; nil when it has no volume control (for example HDMI).
    private(set) var volume: Float?
    /// Whether it is muted.
    private(set) var isMuted = false
    /// Whether its volume can be changed here.
    private(set) var canSetVolume = false
    /// Whether it is headphones.
    private(set) var isCurrentHeadphones = false
    /// Whether the model has read the system at least once.
    private(set) var hasRead = false

    /// Called when headphones are disconnected (see ``SoundRules/headphonesDisconnected``).
    @ObservationIgnored var onHeadphonesDisconnected: (@MainActor () -> Void)?

    @ObservationIgnored private let hardware: any SoundHardware
    @ObservationIgnored private var observedOutput: AudioObjectID?
    @ObservationIgnored private var isObserving = false
    @ObservationIgnored private var lastOutputState: SoundOutputState?

    init(hardware: any SoundHardware) {
        self.hardware = hardware
    }

    /// Reads the system and follows its changes until ``stop()``.
    func start() {
        isObserving = true
        observedOutput = nil
        refresh()
    }

    /// Stops following changes.
    func stop() {
        isObserving = false
        observedOutput = nil
        hardware.stopObserving()
    }

    /// Reads everything again, and listens to the current output if it changed.
    func refresh() {
        let outputs = hardware.outputDevices()
        let defaultID = hardware.defaultOutput()
        let current = defaultID.flatMap { id in outputs.first { $0.id == id } }
        self.outputs = outputs
        self.current = current
        volume = current.flatMap { hardware.volume($0.id) }
        isMuted = current.flatMap { hardware.isMuted($0.id) } ?? false
        canSetVolume = current.map { hardware.canSetVolume($0.id) } ?? false
        isCurrentHeadphones = current.map(hardware.isHeadphones) ?? false
        hasRead = true
        noteOutput(current)
        if isObserving, defaultID != observedOutput {
            observedOutput = defaultID
            hardware.observe(output: defaultID) { [weak self] in self?.refresh() }
        }
    }

    private func noteOutput(_ current: AudioDevice?) {
        let state = current.map { SoundOutputState(uid: $0.uid, isHeadphones: isCurrentHeadphones) }
        let disconnected = SoundRules.headphonesDisconnected(
            previous: lastOutputState, current: state, connectedUIDs: Set(outputs.map(\.uid)))
        lastOutputState = state
        if disconnected { onHeadphonesDisconnected?() }
    }

    // MARK: - Changes

    /// Plays through `device` from now on.
    func select(_ device: AudioDevice) {
        perform("switch output") { try hardware.setDefaultOutput(device.id) }
    }

    /// Switches to the next output in the list, wrapping round.
    func selectNextOutput() {
        guard let next = SoundRules.nextOutput(after: current?.uid, in: outputs) else { return }
        select(next)
    }

    /// Sets the current output's volume, unmuting it as the volume keys do.
    func setVolume(_ volume: Float) {
        guard let current, canSetVolume else { return }
        perform("set volume") {
            try hardware.setVolume(volume, current.id)
            if isMuted, volume > 0, hardware.isMuted(current.id) != nil { try hardware.setMuted(false, current.id) }
        }
    }

    /// Lowers the current output's volume to `level` if it is louder.
    func lowerVolume(to level: Float) {
        guard let volume, volume > level else { return }
        setVolume(level)
    }

    /// Mutes or unmutes the current output.
    func toggleMute() {
        guard let current, hardware.isMuted(current.id) != nil else { return }
        perform("mute") { try hardware.setMuted(!isMuted, current.id) }
    }

    /// Whether the current output can be muted.
    var canMute: Bool { current.map { hardware.isMuted($0.id) != nil } ?? false }

    private func perform(_ action: String, _ change: () throws -> Void) {
        do {
            try change()
        } catch {
            Self.logger.error("Couldn't \(action, privacy: .public): \(String(describing: error), privacy: .public)")
        }
        refresh()
    }
}
