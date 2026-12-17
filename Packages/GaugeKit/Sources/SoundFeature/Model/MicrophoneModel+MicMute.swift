import CoreAudio
import Foundation
import SystemKit

/// Mic Mute: silences every input, keeps them silent, and puts each back exactly as it was.
///
/// - **Muting.** Each input's mute switch goes on and its level to 0: on many Macs the switch
///   alone doesn't stop capture. What each was before is saved first, once, so another app
///   raising a level meanwhile doesn't change what comes back. An input the user had already
///   silenced is left alone, so turning Mic Mute off never opens it.
/// - **Checking.** Every input is read back. One that isn't silent (a slow or stubborn driver)
///   is tried again after 0.25, 1, 3 and 8 seconds, then named in a warning. A level raised by
///   another app while Mic Mute is on is put back to 0, and new inputs are muted as they come.
/// - **Restoring.** Each input gets its saved mute and level back, read back and retried after
///   0.25 and 1 second. An input unplugged meanwhile gets its levels back when it returns.
/// - **Relaunch.** Mic Mute stays on across a relaunch, with what it saved.
/// - **Call apps.** Optionally, a call app unmuting a microphone it is recording from (its own
///   mute button) turns Mic Mute off everywhere.
extension MicrophoneModel {
    /// The waits before each retry of muting.
    static let muteRetries: [TimeInterval] = [0.25, 1, 3, 8]
    /// The waits before each retry of restoring.
    static let restoreRetries: [TimeInterval] = [0.25, 1]
    /// A level at or below this counts as reopened only above it: drivers echo tiny values.
    static let reopenedLevel: Float = 0.01

    /// Turns Mic Mute on or off.
    func toggleMicMute() {
        if isMicMuted { unmute() } else { mute() }
        refresh()
    }

    private func mute() {
        generation += 1
        saved = [:]
        userSilenced = []
        confirmed = []
        warning = nil
        isMicMuted = true
        enforceMute(hardware.devices(.input))
        verifyMute(attempt: 0)
        onMicMuteChanged?(true)
    }

    private func unmute() {
        generation += 1
        let present = Set(hardware.devices(.input).map(\.uid))
        for (uid, state) in saved where !present.contains(uid) { owed[uid] = state }
        let restoring = saved.filter { present.contains($0.key) }
        saved = [:]
        userSilenced = []
        confirmed = []
        warning = nil
        isMicMuted = false
        save()
        restore(restoring, attempt: 0)
        onMicMuteChanged?(false)
    }

    /// Silences every input in `devices` it owns or newly takes, saving each one's state first.
    func enforceMute(_ devices: [AudioDevice]) {
        let recording = allowsCallAppsToUnmute ? hardware.recordingDevices() : []
        for device in devices where !userSilenced.contains(device.uid) {
            let controls = controls(device)
            if saved[device.uid] == nil {
                guard !isSilencedByUser(controls) else {
                    userSilenced.insert(device.uid)
                    continue
                }
                saved[device.uid] = SavedInputState(wasMuted: controls.muted, volume: controls.volume)
            }
            if confirmed.contains(device.uid), isReopened(controls), recording.contains(device.id) {
                // A call app's own unmute: hand the microphones back.
                toggleMicMute()
                return
            }
            silence(device, controls)
        }
        save()
    }

    /// Reads every owned input back; retries those not silent, then warns about them.
    func verifyMute(attempt: Int) {
        let all = hardware.devices(.input)
        // An unreadable list proves nothing: it is retried, and warned about, like a loud input.
        let unreadable = hardware.lastListFailed
        let devices = all.filter { saved[$0.uid] != nil }
        let loud = devices.filter { !isSilent(controls($0)) }
        confirmed.formUnion(devices.filter { !loud.contains($0) }.map(\.uid))
        guard !loud.isEmpty || unreadable else {
            warning = nil
            return
        }
        guard attempt < Self.muteRetries.count else {
            warning = unreadable ? .unreadable : .notMuted(loud.map(\.name))
            return
        }
        let generation = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.muteRetries[attempt]) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isMicMuted, self.generation == generation else { return }
                self.enforceMute(self.hardware.devices(.input))
                self.verifyMute(attempt: attempt + 1)
            }
        }
    }

    /// Puts `states` back on the inputs; retries those that don't read back, then warns.
    private func restore(_ states: [String: SavedInputState], attempt: Int) {
        let devices = hardware.devices(.input)
        var failed: [String: SavedInputState] = [:]
        for (uid, state) in states {
            guard let device = devices.first(where: { $0.uid == uid }) else {
                owed[uid] = state
                continue
            }
            write(state, to: device)
            if !matches(state, controls(device)) { failed[uid] = state }
        }
        save()
        guard !failed.isEmpty else { return }
        guard attempt < Self.restoreRetries.count else {
            warning = .notRestored(devices.filter { failed[$0.uid] != nil }.map(\.name))
            return
        }
        let generation = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.restoreRetries[attempt]) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isMicMuted, self.generation == generation else { return }
                self.restore(failed, attempt: attempt + 1)
            }
        }
    }

    /// Inputs unplugged while Mic Mute was on get their levels back when they return.
    func restoreOwed(_ devices: [AudioDevice]) {
        let returning = owed.filter { uid, _ in devices.contains { $0.uid == uid } }
        guard !returning.isEmpty else { return }
        for uid in returning.keys { owed[uid] = nil }
        restore(returning, attempt: 0)
    }

    /// While Mic Mute is on, every input is watched, so a level raised elsewhere is caught.
    func observeInputsWhileMuted(_ devices: [AudioDevice]) {
        guard isMicMuted else {
            for key in mutedObservers { hardware.stopObserving(key: key) }
            mutedObservers = []
            return
        }
        for device in devices {
            let key = "micMute.\(device.uid)"
            guard mutedObservers.insert(key).inserted else { continue }
            hardware.observe(key: key, device: device.id, scope: .input) { [weak self] in
                guard let self, self.isMicMuted else { return }
                self.enforceMute(self.hardware.devices(.input))
            }
        }
    }

    // MARK: - Controls

    /// An input's mute and level as they read now; nil for a control it doesn't have.
    struct Controls {
        let muted: Bool?
        let volume: Float?
    }

    private func controls(_ device: AudioDevice) -> Controls {
        Controls(
            muted: hardware.canMute(device.id, scope: .input) ? hardware.isMuted(device.id, scope: .input) : nil,
            volume: hardware.canSetVolume(device.id, scope: .input) ? hardware.volume(device.id, scope: .input) : nil)
    }

    /// Silent: its level reads 0, or, with no level control, its mute is on.
    private func isSilent(_ controls: Controls) -> Bool {
        if let volume = controls.volume { return volume == 0 }
        return controls.muted == true
    }

    private func isSilencedByUser(_ controls: Controls) -> Bool {
        guard controls.muted != nil || controls.volume != nil else { return false }
        return controls.muted != false && (controls.volume ?? 0) == 0
    }

    private func isReopened(_ controls: Controls) -> Bool {
        controls.muted == false || (controls.volume ?? 0) > Self.reopenedLevel
    }

    private func silence(_ device: AudioDevice, _ controls: Controls) {
        do {
            if controls.muted == false { try hardware.setMuted(true, device.id, scope: .input) }
            if let volume = controls.volume, volume != 0 { try hardware.setVolume(0, device.id, scope: .input) }
        } catch {
            Self.logger.error("Couldn't mute an input: \(String(describing: error), privacy: .public)")
        }
    }

    private func write(_ state: SavedInputState, to device: AudioDevice) {
        do {
            if let volume = state.volume { try hardware.setVolume(volume, device.id, scope: .input) }
            if let wasMuted = state.wasMuted { try hardware.setMuted(wasMuted, device.id, scope: .input) }
        } catch {
            Self.logger.error("Couldn't restore an input: \(String(describing: error), privacy: .public)")
        }
    }

    private func matches(_ state: SavedInputState, _ controls: Controls) -> Bool {
        let volumeMatches = state.volume.map { abs(($0) - (controls.volume ?? -1)) < 0.005 } ?? true
        let muteMatches = state.wasMuted.map { $0 == controls.muted } ?? true
        return volumeMatches && muteMatches
    }

    func save() {
        defaults.set(isMicMuted, forKey: MicMuteKey.isOn)
        if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: MicMuteKey.saved) }
        if let data = try? JSONEncoder().encode(owed) { defaults.set(data, forKey: MicMuteKey.owed) }
    }
}
