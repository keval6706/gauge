import CoreAudio
import Testing

@testable import SystemKit

/// Pins how a device's volume controls combine into one value, and how transports are named.
struct AudioVolumeTests {
    @Test func aMainControlIsTakenAsIs() {
        #expect(AudioVolume.combined([0.4]) == 0.4)
    }

    @Test func channelsAreAveraged() {
        #expect(AudioVolume.combined([0.2, 0.6]) == 0.4)
    }

    @Test func noControlsMeansNoVolume() {
        #expect(AudioVolume.combined([]) == nil)
        #expect(AudioVolume.combined([.nan]) == nil)
    }

    @Test func valuesAreClampedToTheRange() {
        #expect(AudioVolume.clamped(1.4) == 1)
        #expect(AudioVolume.clamped(-0.2) == 0)
        #expect(AudioVolume.clamped(.infinity) == 0)
        #expect(AudioVolume.combined([1.2, 1.2]) == 1)
    }

    @Test func transportsAreNamed() {
        #expect(AudioTransport(code: kAudioDeviceTransportTypeBuiltIn) == .builtIn)
        #expect(AudioTransport(code: kAudioDeviceTransportTypeBluetoothLE) == .bluetooth)
        #expect(AudioTransport(code: kAudioDeviceTransportTypeAirPlay) == .airPlay)
        #expect(AudioTransport(code: 0) == .other)
    }

    /// Reads the real devices; every Mac lists at least one, and every device has a uid.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GAUGE_SKIP_HARDWARE"] == nil))
    func listsRealDevices() throws {
        let devices = try AudioHardware.devices()
        #expect(!devices.isEmpty)
        #expect(devices.allSatisfy { !$0.uid.isEmpty })
    }
}
