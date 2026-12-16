import CoreAudio
import Foundation
import GaugeCore
import SystemKit
import Testing

@testable import SoundFeature

/// An audio system held in memory: devices, the default output, volumes and mutes.
@MainActor
final class FakeSoundHardware: SoundHardware {
    var outputs: [AudioDevice]
    var defaultID: AudioObjectID?
    var volumes: [AudioObjectID: Float] = [:]
    var mutes: [AudioObjectID: Bool] = [:]
    var headphones: Set<AudioObjectID> = []
    private(set) var observedOutputs: [AudioObjectID?] = []
    private var onChange: (@MainActor () -> Void)?

    init(outputs: [AudioDevice], defaultID: AudioObjectID?) {
        self.outputs = outputs
        self.defaultID = defaultID
    }

    func outputDevices() -> [AudioDevice] { outputs }
    func defaultOutput() -> AudioObjectID? { defaultID }
    func setDefaultOutput(_ id: AudioObjectID) throws { defaultID = id }
    func volume(_ id: AudioObjectID) -> Float? { volumes[id] }
    func setVolume(_ volume: Float, _ id: AudioObjectID) throws { volumes[id] = volume }
    func isMuted(_ id: AudioObjectID) -> Bool? { mutes[id] }
    func setMuted(_ muted: Bool, _ id: AudioObjectID) throws { mutes[id] = muted }
    func canSetVolume(_ id: AudioObjectID) -> Bool { volumes[id] != nil }
    func isHeadphones(_ device: AudioDevice) -> Bool { headphones.contains(device.id) }

    func observe(output: AudioObjectID?, onChange: @escaping @MainActor () -> Void) {
        observedOutputs.append(output)
        self.onChange = onChange
    }

    func stopObserving() { onChange = nil }

    /// What Core Audio does when something changes outside Gauge.
    func report() { onChange?() }
}

/// Pins the model: it reads and follows the system, switches outputs, sets volume and mute,
/// and lowers the volume when headphones disconnect.
@MainActor
struct SoundModelTests {
    private let speakers = device(1, "Speakers", transport: .builtIn)
    private let airPods = device(3, "AirPods", transport: .bluetooth)

    private func hardware() -> FakeSoundHardware {
        let hardware = FakeSoundHardware(outputs: [speakers, airPods], defaultID: 1)
        hardware.volumes = [1: 0.5, 3: 0.8]
        hardware.mutes = [1: false, 3: false]
        hardware.headphones = [3]
        return hardware
    }

    @Test func readsTheCurrentOutput() {
        let model = SoundModel(hardware: hardware())
        model.start()
        #expect(model.current == speakers)
        #expect(model.volume == 0.5)
        #expect(model.canSetVolume)
        #expect(model.outputs == [speakers, airPods])
    }

    @Test func followsChangesMadeElsewhere() {
        let hardware = hardware()
        let model = SoundModel(hardware: hardware)
        model.start()
        hardware.volumes[1] = 0.1
        hardware.report()
        #expect(model.volume == 0.1)
        hardware.defaultID = 3
        hardware.report()
        #expect(model.current == airPods)
        #expect(hardware.observedOutputs == [1, 3])
    }

    @Test func stoppingStopsFollowing() {
        let hardware = hardware()
        let model = SoundModel(hardware: hardware)
        model.start()
        model.stop()
        hardware.volumes[1] = 0.1
        hardware.report()
        #expect(model.volume == 0.5)
    }

    @Test func switchesToTheNextOutput() {
        let hardware = hardware()
        let model = SoundModel(hardware: hardware)
        model.start()
        model.selectNextOutput()
        #expect(hardware.defaultID == 3)
        #expect(model.current == airPods)
    }

    @Test func settingTheVolumeUnmutes() {
        let hardware = hardware()
        hardware.mutes[1] = true
        let model = SoundModel(hardware: hardware)
        model.start()
        model.setVolume(0.3)
        #expect(hardware.volumes[1] == 0.3)
        #expect(hardware.mutes[1] == false)
    }

    @Test func togglesMute() {
        let hardware = hardware()
        let model = SoundModel(hardware: hardware)
        model.start()
        model.toggleMute()
        #expect(model.isMuted)
        model.toggleMute()
        #expect(!model.isMuted)
    }

    @Test func aDeviceWithoutVolumeControlShowsNoVolume() {
        let hardware = hardware()
        hardware.volumes[1] = nil
        let model = SoundModel(hardware: hardware)
        model.start()
        #expect(model.volume == nil)
        #expect(!model.canSetVolume)
        model.setVolume(0.4)
        #expect(hardware.volumes[1] == nil)
    }

    @Test func headphonesDisconnectingLowersTheVolumeWhenTurnedOn() throws {
        let hardware = hardware()
        hardware.defaultID = 3
        let preferences = SoundPreferences(defaults: try #require(UserDefaults(suiteName: #function)))
        preferences.lowersOnHeadphonesDisconnect = true
        preferences.disconnectVolume = 0.25
        hardware.volumes[1] = 0.9
        let monitor = SoundMonitor(hardware: hardware, preferences: preferences, settings: SettingsStore())
        monitor.model.start()
        // The AirPods turn off: they leave the list and macOS falls back to the speakers.
        hardware.outputs = [speakers]
        hardware.defaultID = 1
        hardware.report()
        #expect(hardware.volumes[1] == 0.25)
    }

    @Test func headphonesDisconnectingLeavesTheVolumeWhenOff() throws {
        let hardware = hardware()
        hardware.defaultID = 3
        let preferences = SoundPreferences(defaults: try #require(UserDefaults(suiteName: #function)))
        preferences.lowersOnHeadphonesDisconnect = false
        hardware.volumes[1] = 0.9
        let monitor = SoundMonitor(hardware: hardware, preferences: preferences, settings: SettingsStore())
        monitor.model.start()
        hardware.outputs = [speakers]
        hardware.defaultID = 1
        hardware.report()
        #expect(hardware.volumes[1] == 0.9)
    }

    @Test func theMenuBarShowsThePercentAndMute() {
        let hardware = hardware()
        let model = SoundModel(hardware: hardware)
        model.start()
        var reading = SoundMonitor.menuBarReading(model)
        #expect(reading.valueText == Formatters.percent(0.5))
        #expect(reading.symbolName == "speaker.wave.2.fill")
        model.toggleMute()
        reading = SoundMonitor.menuBarReading(model)
        #expect(reading.symbolName == "speaker.slash.fill")
        #expect(reading.fraction == 0)
    }
}
