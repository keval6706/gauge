import CoreAudio
import Foundation
import SystemKit
import Testing

@testable import SoundFeature

/// Pins Mic Mute: it mutes inputs with a mute, zeroes those with only a level, names those
/// with neither, mutes inputs that appear while on, and puts everything back when turned off.
@MainActor
struct MicrophoneModelTests {
    private let builtIn = AudioDevice(
        id: 10, uid: "mic-10", name: "MacBook Pro Microphone", transport: .builtIn, hasOutput: false, hasInput: true)
    private let usb = AudioDevice(
        id: 11, uid: "mic-11", name: "USB Mic", transport: .usb, hasOutput: false, hasInput: true)
    private let webcam = AudioDevice(
        id: 12, uid: "mic-12", name: "Webcam", transport: .usb, hasOutput: false, hasInput: true)

    private func hardware() -> FakeSoundHardware {
        let hardware = FakeSoundHardware(outputs: [], defaultID: nil)
        hardware.inputs = [builtIn, usb]
        hardware.defaultInputID = 10
        hardware.inputMutes = [10: false]
        hardware.inputVolumes = [10: 0.7, 11: 0.6]
        return hardware
    }

    private func defaults(_ name: String = #function) throws -> UserDefaults {
        let defaults = try #require(UserDefaults(suiteName: "mic-\(name)"))
        defaults.removePersistentDomain(forName: "mic-\(name)")
        return defaults
    }

    @Test func readsTheCurrentInput() throws {
        let model = MicrophoneModel(hardware: hardware(), defaults: try defaults())
        model.start()
        #expect(model.current == builtIn)
        #expect(model.volume == 0.7)
        #expect(!model.isMicMuted)
    }

    @Test func micMuteMutesOrZeroesEachInputAndRestores() throws {
        let hardware = hardware()
        let model = MicrophoneModel(hardware: hardware, defaults: try defaults())
        model.start()
        model.toggleMicMute()
        #expect(model.isMicMuted)
        #expect(hardware.inputMutes[10] == true)
        #expect(hardware.inputVolumes[11] == 0)
        model.toggleMicMute()
        #expect(!model.isMicMuted)
        #expect(hardware.inputMutes[10] == false)
        #expect(hardware.inputVolumes[11] == 0.6)
    }

    @Test func namesInputsItCannotMute() throws {
        let hardware = hardware()
        hardware.inputs.append(webcam)
        let model = MicrophoneModel(hardware: hardware, defaults: try defaults())
        model.start()
        model.toggleMicMute()
        #expect(model.unmutableInputs == ["Webcam"])
    }

    @Test func anInputThatAppearsWhileOnIsMuted() throws {
        let hardware = hardware()
        hardware.inputs = [builtIn]
        let model = MicrophoneModel(hardware: hardware, defaults: try defaults())
        model.start()
        model.toggleMicMute()
        hardware.inputs = [builtIn, usb]
        hardware.report()
        #expect(hardware.inputVolumes[11] == 0)
        model.toggleMicMute()
        #expect(hardware.inputVolumes[11] == 0.6)
    }

    @Test func micMuteSurvivesARelaunch() throws {
        let hardware = hardware()
        let defaults = try defaults()
        MicrophoneModel(hardware: hardware, defaults: defaults).toggleMicMute()
        let relaunched = MicrophoneModel(hardware: hardware, defaults: defaults)
        #expect(relaunched.isMicMuted)
        relaunched.toggleMicMute()
        #expect(hardware.inputMutes[10] == false)
        #expect(hardware.inputVolumes[11] == 0.6)
    }

    @Test func theMicItemShowsTheState() throws {
        let model = MicrophoneModel(hardware: hardware(), defaults: try defaults())
        #expect(SoundMonitor.micReading(model).symbolName == "mic.fill")
        model.toggleMicMute()
        #expect(SoundMonitor.micReading(model).symbolName == "mic.slash.fill")
    }
}
