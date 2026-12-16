import CoreAudio
import Foundation

/// One output stream of a device: a run of its channels in one format.
public struct AudioOutputStream: Sendable, Equatable {
    /// The stream's object.
    public let id: AudioObjectID
    /// The device channel its first channel is, counting from 1.
    public let startingChannel: Int
    /// How many channels it carries.
    public let channels: Int
    /// Whether its samples are 32-bit native-endian floats, which the renderer handles.
    public let isFloat: Bool

    /// Creates a stream description.
    public init(id: AudioObjectID, startingChannel: Int, channels: Int, isFloat: Bool) {
        self.id = id
        self.startingChannel = startingChannel
        self.channels = channels
        self.isFloat = isFloat
    }
}

/// A tap's sample format, as its IOProc receives it.
public struct AudioTapFormat: Sendable, Equatable {
    /// Its channel count.
    public let channels: Int
    /// Whether its channels share one interleaved buffer.
    public let isInterleaved: Bool
    /// Its sample rate in hertz.
    public let sampleRate: Double

    /// Creates a format description.
    public init(channels: Int, isInterleaved: Bool, sampleRate: Double) {
        self.channels = channels
        self.isInterleaved = isInterleaved
        self.sampleRate = sampleRate
    }
}

extension AudioHardware {
    /// The device with uid `uid`, if it is connected.
    public static func deviceID(uid: String) -> AudioObjectID? {
        devicesByUID()[uid]
    }

    /// Every device's id by its uid.
    public static func devicesByUID() -> [String: AudioObjectID] {
        let devices = (try? devices()) ?? []
        return Dictionary(devices.map { ($0.uid, $0.id) }, uniquingKeysWith: { first, _ in first })
    }

    /// The device's output streams, in channel order.
    public static func outputStreams(of device: AudioObjectID) -> [AudioOutputStream] {
        let ids: [AudioObjectID] =
            (try? array(device, address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput))) ?? []
        return ids.compactMap { id in
            guard
                let format: AudioStreamBasicDescription = try? value(
                    id, address(kAudioStreamPropertyVirtualFormat, kAudioObjectPropertyScopeGlobal))
            else { return nil }
            let start: UInt32 =
                (try? value(id, address(kAudioStreamPropertyStartingChannel, kAudioObjectPropertyScopeGlobal))) ?? 1
            return AudioOutputStream(
                id: id, startingChannel: Int(start), channels: Int(format.mChannelsPerFrame),
                isFloat: isNativeFloat(format))
        }
        .sorted { $0.startingChannel < $1.startingChannel }
    }

    /// The channels of the output stream holding the device's stereo pair (the left channel
    /// macOS plays stereo on); 2 when that can't be read.
    public static func stereoStreamChannels(of device: AudioObjectID) -> Int {
        let stereo = address(kAudioDevicePropertyPreferredChannelsForStereo, kAudioObjectPropertyScopeOutput)
        let pair: [UInt32] = (try? array(device, stereo)) ?? []
        let left = Int(pair.first ?? 1)
        let streams = outputStreams(of: device)
        let stream = streams.first { left >= $0.startingChannel && left < $0.startingChannel + $0.channels }
        return stream?.channels ?? streams.first?.channels ?? 2
    }

    /// How much louder to play a stereo mixdown tap of an app playing to `devices`.
    ///
    /// The mixdown divides the app's level by the channel pairs of the stream it plays on, so a
    /// 6-channel output makes it three times quieter. This is that factor, capped at 4; with
    /// several devices the smallest wins, so it can't come out too loud. A device that can't be
    /// read counts as stereo; an aggregate counts by the devices in it.
    public static func mixdownCompensation(devices: [AudioObjectID]) -> Float {
        let factors = devices.flatMap(expandingAggregates).map { device -> Float in
            Float(max(stereoStreamChannels(of: device), 2)) / 2
        }
        guard let smallest = factors.min() else { return 1 }
        return min(max(smallest, 1), 4)
    }

    /// The devices inside `device` if it is an aggregate, else `device`.
    static func expandingAggregates(_ device: AudioObjectID) -> [AudioObjectID] {
        let active = address(kAudioAggregateDevicePropertyActiveSubDeviceList, kAudioObjectPropertyScopeGlobal)
        let inside: [AudioObjectID] = (try? array(device, active)) ?? []
        return inside.isEmpty ? [device] : inside
    }

    /// The tap's format, or nil if it can't be read.
    public static func tapFormat(_ tap: AudioObjectID) -> AudioTapFormat? {
        guard
            let format: AudioStreamBasicDescription = try? value(
                tap, address(kAudioTapPropertyFormat, kAudioObjectPropertyScopeGlobal)),
            format.mChannelsPerFrame > 0, format.mSampleRate > 0
        else { return nil }
        return AudioTapFormat(
            channels: Int(format.mChannelsPerFrame),
            isInterleaved: format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0, sampleRate: format.mSampleRate)
    }

    /// The device's nominal sample rate.
    public static func sampleRate(of device: AudioObjectID) -> Double? {
        try? value(device, address(kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal))
    }

    /// Whether `format` is 32-bit native-endian float PCM, one frame per packet.
    static func isNativeFloat(_ format: AudioStreamBasicDescription) -> Bool {
        format.mFormatID == kAudioFormatLinearPCM && format.mFormatFlags & kAudioFormatFlagIsFloat != 0
            && format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0 && format.mBitsPerChannel == 32
            && format.mFramesPerPacket == 1
    }
}
