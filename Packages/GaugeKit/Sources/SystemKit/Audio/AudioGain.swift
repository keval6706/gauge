import CoreAudio
import Foundation

/// Copies an app's tapped audio to an output with a gain applied, on Core Audio's real-time
/// thread: no allocation, no locks, no Swift concurrency.
///
/// - The gain moves to a new value across one buffer (a few milliseconds), so moving a slider
///   doesn't click.
/// - Above full scale a soft limiter rounds peaks off instead of clipping, so a boost past
///   100% stays clean.
/// - Channels map across by index, wrapping, so stereo plays on a stereo or multichannel
///   output alike; output frames past the tapped ones are silent.
public struct AudioGainProcessor: Sendable {
    /// Where the limiter starts to round peaks off.
    public static let limiterThreshold: Float = 0.9
    /// The gain applied at the end of the last buffer.
    public private(set) var currentGain: Float

    /// A processor starting at `gain`.
    public init(gain: Float = 1) {
        currentGain = gain
    }

    /// `sample` with peaks above ``limiterThreshold`` rounded off smoothly towards 1.
    public static func limit(_ sample: Float) -> Float {
        let magnitude = abs(sample)
        guard magnitude > limiterThreshold, magnitude.isFinite else { return magnitude.isFinite ? sample : 0 }
        let headroom = 1 - limiterThreshold
        let limited = limiterThreshold + headroom * tanh((magnitude - limiterThreshold) / headroom)
        return sample < 0 ? -limited : limited
    }

    /// Renders `input` into `output` with the gain moving to `target`.
    public mutating func process(
        input: UnsafeMutableAudioBufferListPointer, output: UnsafeMutableAudioBufferListPointer, target: Float
    ) {
        let inputChannels = Self.channelCount(input)
        let frames = min(Self.frameCount(input), Self.frameCount(output))
        let start = currentGain
        let step = frames > 0 ? (target - start) / Float(frames) : 0
        var outputChannelBase = 0
        for buffer in output {
            let channels = Int(buffer.mNumberChannels)
            guard let data = buffer.mData?.assumingMemoryBound(to: Float.self), channels > 0 else { continue }
            let total = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / channels
            for frame in 0..<total {
                let gain = start + step * Float(frame)
                for channel in 0..<channels {
                    let index = frame * channels + channel
                    guard frame < frames, inputChannels > 0 else {
                        data[index] = 0
                        continue
                    }
                    let source = Self.sample(
                        input, channel: (outputChannelBase + channel) % inputChannels, frame: frame)
                    data[index] = Self.limit(source * gain)
                }
            }
            outputChannelBase += channels
        }
        currentGain = target
    }

    /// The number of channels across every buffer.
    static func channelCount(_ list: UnsafeMutableAudioBufferListPointer) -> Int {
        list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    /// The frames in the list: the fewest any buffer holds.
    static func frameCount(_ list: UnsafeMutableAudioBufferListPointer) -> Int {
        var frames = Int.max
        for buffer in list where buffer.mNumberChannels > 0 {
            frames = min(frames, Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / Int(buffer.mNumberChannels))
        }
        return frames == .max ? 0 : frames
    }

    /// The sample of overall channel `channel` (counting across buffers) at `frame`.
    static func sample(_ list: UnsafeMutableAudioBufferListPointer, channel: Int, frame: Int) -> Float {
        var base = 0
        for buffer in list {
            let channels = Int(buffer.mNumberChannels)
            if channel < base + channels, let data = buffer.mData?.assumingMemoryBound(to: Float.self) {
                return data[frame * channels + (channel - base)]
            }
            base += channels
        }
        return 0
    }
}
