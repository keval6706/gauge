import CoreAudio
import Foundation

/// A process Core Audio knows as an audio client.
public struct AudioProcess: Sendable, Equatable {
    /// Its Core Audio process object, which a tap names.
    public let objectID: AudioObjectID
    /// Its process id.
    public let pid: pid_t
    /// Its bundle identifier, empty for a tool without one.
    public let bundleID: String
    /// Whether it is playing audio now.
    public let isPlaying: Bool
    /// The devices it is playing to now, which may be private ones (a call's voice processing)
    /// that the device list doesn't show.
    public let outputDeviceIDs: [AudioObjectID]

    /// Creates a process description.
    public init(
        objectID: AudioObjectID, pid: pid_t, bundleID: String, isPlaying: Bool, outputDeviceIDs: [AudioObjectID] = []
    ) {
        self.objectID = objectID
        self.pid = pid
        self.bundleID = bundleID
        self.isPlaying = isPlaying
        self.outputDeviceIDs = outputDeviceIDs
    }
}

/// Lists the processes using audio (macOS 14.2 and later).
@available(macOS 14.2, *)
public enum AudioProcesses {
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    /// Every process Core Audio lists, playing or not.
    public static func all() -> [AudioProcess] {
        var address = AudioHardware.address(kAudioHardwarePropertyProcessObjectList, kAudioObjectPropertyScopeGlobal)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap(process)
    }

    private static func process(_ id: AudioObjectID) -> AudioProcess? {
        guard let pid: pid_t = read(id, kAudioProcessPropertyPID) else { return nil }
        let running: UInt32 = read(id, kAudioProcessPropertyIsRunningOutput) ?? 0
        return AudioProcess(
            objectID: id, pid: pid, bundleID: bundleID(id) ?? "", isPlaying: running != 0,
            outputDeviceIDs: outputDevices(id))
    }

    private static func outputDevices(_ id: AudioObjectID) -> [AudioObjectID] {
        var address = AudioHardware.address(kAudioProcessPropertyDevices, kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func read<T: BitwiseCopyable>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> T? {
        var address = AudioHardware.address(selector, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(MemoryLayout<T>.size)
        let pointer = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { pointer.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, pointer) == noErr else { return nil }
        return pointer.pointee
    }

    private static func bundleID(_ id: AudioObjectID) -> String? {
        var address = AudioHardware.address(kAudioProcessPropertyBundleID, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var result: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &result) == noErr, let result else { return nil }
        return result.takeRetainedValue() as String
    }

    /// Calls `handler` on the main queue when the process list changes.
    public static func listen(handler: @escaping @Sendable () -> Void) -> AudioListenerToken {
        AudioHardware.listen(
            system, kAudioHardwarePropertyProcessObjectList, scope: kAudioObjectPropertyScopeGlobal, handler: handler)
    }

    /// Calls `handler` on the main queue when `process` starts or stops playing or moves to
    /// other devices. It listens to "is running" as well, which some macOS versions change
    /// without announcing "is running output".
    public static func listen(process: AudioObjectID, handler: @escaping @Sendable () -> Void)
        -> [AudioListenerToken]
    {
        [
            AudioHardware.listen(
                process, kAudioProcessPropertyIsRunningOutput, scope: kAudioObjectPropertyScopeGlobal,
                handler: handler),
            AudioHardware.listen(
                process, kAudioProcessPropertyIsRunning, scope: kAudioObjectPropertyScopeGlobal, handler: handler),
            AudioHardware.listen(
                process, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeOutput, handler: handler),
        ]
    }
}
