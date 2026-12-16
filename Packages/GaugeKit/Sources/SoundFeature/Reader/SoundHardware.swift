import CoreAudio
import GaugeCore
import SystemKit

/// The audio system as the Sound module sees it: devices, the defaults, volume and mute on
/// either side, and change notifications. ``SystemSoundHardware`` is the real one; tests use
/// a fake.
@MainActor
protocol SoundHardware: AnyObject {
    /// Devices that can play (`.output`) or record (`.input`), in the system's order.
    func devices(_ scope: AudioScope) -> [AudioDevice]
    /// The default device's id for `scope`, or nil when there is none.
    func defaultDevice(_ scope: AudioScope) -> AudioObjectID?
    /// Makes `id` the default device for `scope`.
    func setDefaultDevice(_ id: AudioObjectID, scope: AudioScope) throws
    /// The volume of `id` for `scope`, 0...1; nil without a volume control.
    func volume(_ id: AudioObjectID, scope: AudioScope) -> Float?
    /// Sets the volume of `id` for `scope`.
    func setVolume(_ volume: Float, _ id: AudioObjectID, scope: AudioScope) throws
    /// Whether `id` is muted for `scope`; nil without a mute control.
    func isMuted(_ id: AudioObjectID, scope: AudioScope) -> Bool?
    /// Mutes or unmutes `id` for `scope`.
    func setMuted(_ muted: Bool, _ id: AudioObjectID, scope: AudioScope) throws
    /// Whether the volume of `id` for `scope` can be changed.
    func canSetVolume(_ id: AudioObjectID, scope: AudioScope) -> Bool
    /// Whether `id` can be muted for `scope`.
    func canMute(_ id: AudioObjectID, scope: AudioScope) -> Bool
    /// Whether output `device` is headphones now.
    func isHeadphones(_ device: AudioDevice) -> Bool
    /// Calls `onChange` when the device list or a default changes, or the volume, mute or
    /// data source of `device` in `scope` does, until `stopObserving(key:)` with the same key.
    /// A second call with a key replaces the first.
    func observe(key: String, device: AudioObjectID?, scope: AudioScope, onChange: @escaping @MainActor () -> Void)
    /// Stops the notifications registered under `key`.
    func stopObserving(key: String)
}

/// The Core Audio HAL, through ``AudioHardware``.
@MainActor
final class SystemSoundHardware: SoundHardware {
    private static let logger = Log.logger(category: "sound")
    private var tokens: [String: [AudioListenerToken]] = [:]

    func devices(_ scope: AudioScope) -> [AudioDevice] {
        do {
            return try AudioHardware.devices().filter { scope == .output ? $0.hasOutput : $0.hasInput }
        } catch {
            Self.logger.error("Couldn't list audio devices: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    func defaultDevice(_ scope: AudioScope) -> AudioObjectID? {
        guard let id = try? AudioHardware.defaultDevice(scope), id != kAudioObjectUnknown else { return nil }
        return id
    }

    func setDefaultDevice(_ id: AudioObjectID, scope: AudioScope) throws {
        try AudioHardware.setDefaultDevice(id, scope: scope)
    }

    func volume(_ id: AudioObjectID, scope: AudioScope) -> Float? { AudioHardware.volume(id, scope: scope) }

    func setVolume(_ volume: Float, _ id: AudioObjectID, scope: AudioScope) throws {
        try AudioHardware.setVolume(volume, id, scope: scope)
    }

    func isMuted(_ id: AudioObjectID, scope: AudioScope) -> Bool? { AudioHardware.isMuted(id, scope: scope) }

    func setMuted(_ muted: Bool, _ id: AudioObjectID, scope: AudioScope) throws {
        try AudioHardware.setMuted(muted, id, scope: scope)
    }

    func canSetVolume(_ id: AudioObjectID, scope: AudioScope) -> Bool {
        AudioHardware.canSetVolume(id, scope: scope)
    }

    func canMute(_ id: AudioObjectID, scope: AudioScope) -> Bool { AudioHardware.canMute(id, scope: scope) }

    func isHeadphones(_ device: AudioDevice) -> Bool {
        SoundRules.isHeadphones(device, dataSource: AudioHardware.dataSource(device.id, scope: .output))
    }

    func observe(key: String, device: AudioObjectID?, scope: AudioScope, onChange: @escaping @MainActor () -> Void) {
        stopObserving(key: key)
        let handler: @Sendable () -> Void = { MainActor.assumeIsolated { onChange() } }
        var tokens = AudioHardware.listenForDevices(handler: handler)
        if let device {
            let propertyScope =
                scope == .output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput
            tokens += [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute, kAudioDevicePropertyDataSource]
                .map { AudioHardware.listen(device, $0, scope: propertyScope, handler: handler) }
        }
        self.tokens[key] = tokens
    }

    func stopObserving(key: String) {
        for token in tokens[key] ?? [] { token.cancel() }
        tokens[key] = nil
    }
}
