import CoreAudio
import GaugeCore
import SystemKit

/// The audio system as the Sound module sees it: output devices, the default output, its
/// volume and mute, and change notifications. ``SystemSoundHardware`` is the real one; tests
/// use a fake.
@MainActor
protocol SoundHardware: AnyObject {
    /// Devices that can play, in the system's order.
    func outputDevices() -> [AudioDevice]
    /// The default output's id, or nil when there is none.
    func defaultOutput() -> AudioObjectID?
    /// Makes `id` the default output.
    func setDefaultOutput(_ id: AudioObjectID) throws
    /// The output volume of `id`, 0...1; nil without a volume control.
    func volume(_ id: AudioObjectID) -> Float?
    /// Sets the output volume of `id`.
    func setVolume(_ volume: Float, _ id: AudioObjectID) throws
    /// Whether `id` is muted; nil without a mute control.
    func isMuted(_ id: AudioObjectID) -> Bool?
    /// Mutes or unmutes `id`.
    func setMuted(_ muted: Bool, _ id: AudioObjectID) throws
    /// Whether the volume of `id` can be changed.
    func canSetVolume(_ id: AudioObjectID) -> Bool
    /// Whether `device` is headphones now.
    func isHeadphones(_ device: AudioDevice) -> Bool
    /// Calls `onChange` when the device list, the default output, or the volume, mute or data
    /// source of `output` changes, replacing any earlier call to this method.
    func observe(output: AudioObjectID?, onChange: @escaping @MainActor () -> Void)
    /// Stops every notification.
    func stopObserving()
}

/// The Core Audio HAL, through ``AudioHardware``.
@MainActor
final class SystemSoundHardware: SoundHardware {
    private static let logger = Log.logger(category: "sound")
    private var tokens: [AudioListenerToken] = []

    func outputDevices() -> [AudioDevice] {
        do {
            return try AudioHardware.devices().filter(\.hasOutput)
        } catch {
            Self.logger.error("Couldn't list audio devices: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    func defaultOutput() -> AudioObjectID? {
        guard let id = try? AudioHardware.defaultDevice(.output), id != kAudioObjectUnknown else { return nil }
        return id
    }

    func setDefaultOutput(_ id: AudioObjectID) throws {
        try AudioHardware.setDefaultDevice(id, scope: .output)
    }

    func volume(_ id: AudioObjectID) -> Float? { AudioHardware.volume(id, scope: .output) }

    func setVolume(_ volume: Float, _ id: AudioObjectID) throws {
        try AudioHardware.setVolume(volume, id, scope: .output)
    }

    func isMuted(_ id: AudioObjectID) -> Bool? { AudioHardware.isMuted(id, scope: .output) }

    func setMuted(_ muted: Bool, _ id: AudioObjectID) throws {
        try AudioHardware.setMuted(muted, id, scope: .output)
    }

    func canSetVolume(_ id: AudioObjectID) -> Bool { AudioHardware.canSetVolume(id, scope: .output) }

    func isHeadphones(_ device: AudioDevice) -> Bool {
        SoundRules.isHeadphones(device, dataSource: AudioHardware.dataSource(device.id, scope: .output))
    }

    func observe(output: AudioObjectID?, onChange: @escaping @MainActor () -> Void) {
        stopObserving()
        let handler: @Sendable () -> Void = { MainActor.assumeIsolated { onChange() } }
        var tokens = AudioHardware.listenForDevices(handler: handler)
        if let output {
            let scope = kAudioObjectPropertyScopeOutput
            tokens += [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute, kAudioDevicePropertyDataSource]
                .map { AudioHardware.listen(output, $0, scope: scope, handler: handler) }
        }
        self.tokens = tokens
    }

    func stopObserving() {
        for token in tokens { token.cancel() }
        tokens = []
    }
}
