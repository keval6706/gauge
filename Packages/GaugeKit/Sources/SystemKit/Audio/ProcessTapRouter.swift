import CAtomicFloat
import CoreAudio
import Foundation

/// Plays one app's audio through an output of its own at a volume of its own (macOS 14.2+).
///
/// It taps the app's processes with `mutedWhenTapped`, so macOS stops playing them directly,
/// creates a private aggregate device holding that tap and the chosen output, and copies the
/// tapped audio to the output in an IOProc with ``AudioGainProcessor``. Releasing it (or
/// ``stop()``) tears all three down and the app plays as before. The first tap makes macOS ask
/// for System Audio Recording permission; until it's granted the audio is silent, so callers
/// should only route apps the user changed.
@available(macOS 14.2, *)
public final class ProcessTapRouter: @unchecked Sendable {
    /// The processes tapped.
    public let processObjectIDs: [AudioObjectID]
    /// The output's uid.
    public let outputUID: String

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let gain: OpaquePointer
    private let queue = DispatchQueue(label: "io.github.gauge.sound.tap", qos: .userInteractive)

    /// Starts routing the processes `processObjectIDs` to the output `outputUID` at `volume`
    /// (1 is unchanged, up to 2). Throws if Core Audio refuses any step.
    public init(processObjectIDs: [AudioObjectID], outputUID: String, volume: Float) throws {
        self.processObjectIDs = processObjectIDs
        self.outputUID = outputUID
        guard let gain = gauge_atomic_float_create(volume) else {
            throw SystemKitError.commandFailed("gauge_atomic_float_create")
        }
        self.gain = gain
        do {
            try createTap()
            try createAggregate()
            try startIO()
        } catch {
            stop()
            gauge_atomic_float_destroy(gain)
            throw error
        }
    }

    deinit {
        stop()
        gauge_atomic_float_destroy(gain)
    }

    /// Sets the volume, 0 (silent) to 2 (twice as loud, limited); takes effect within a buffer.
    public func setVolume(_ volume: Float) {
        gauge_atomic_float_store(gain, min(max(volume.isFinite ? volume : 1, 0), 2))
    }

    /// Stops routing and removes the tap and the aggregate device.
    public func stop() {
        if let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
            self.procID = nil
        }
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    private var tapUUID = UUID()

    private func createTap() throws {
        let description = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        description.uuid = tapUUID
        description.muteBehavior = .mutedWhenTapped
        description.isPrivate = true
        description.name = "Gauge"
        var id = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateProcessTap(description, &id), "AudioHardwareCreateProcessTap")
        tapID = id
    }

    private func createAggregate() throws {
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Gauge App Audio",
            kAudioAggregateDeviceUIDKey: "io.github.gauge.tap.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [
                [kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: tapUUID.uuidString]
            ],
        ]
        var id = AudioObjectID(kAudioObjectUnknown)
        try check(
            AudioHardwareCreateAggregateDevice(description as CFDictionary, &id), "AudioHardwareCreateAggregateDevice")
        aggregateID = id
    }

    private func startIO() throws {
        let gain = gain
        var processor = AudioGainProcessor(gain: gauge_atomic_float_load(gain))
        var id: AudioDeviceIOProcID?
        let status = AudioDeviceCreateIOProcIDWithBlock(&id, aggregateID, queue) { _, input, _, output, _ in
            processor.process(
                input: UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)),
                output: UnsafeMutableAudioBufferListPointer(output), target: gauge_atomic_float_load(gain))
        }
        try check(status, "AudioDeviceCreateIOProcIDWithBlock")
        procID = id
        try check(AudioDeviceStart(aggregateID, id), "AudioDeviceStart")
    }

    private func check(_ status: OSStatus, _ operation: String) throws {
        guard status == noErr else { throw SystemKitError.kernel(operation: operation, code: status) }
    }
}
