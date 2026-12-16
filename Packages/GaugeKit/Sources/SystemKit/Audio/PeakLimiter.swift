import Foundation

/// Keeps boosted audio under full scale by turning down only its loud peaks, on Core Audio's
/// real-time thread: storage is allocated up front, and nothing allocates or locks while it runs.
///
/// Audio comes out ``lookahead`` frames late. That delay lets the gain reach the level a peak
/// needs before the peak itself comes out, so nothing is clipped and quiet audio keeps its full
/// boost. Every channel shares one gain, so the stereo image doesn't shift.
///
/// - Attack: a straight line, reaching the needed gain within ``lookahead`` frames.
/// - Hold: the gain stays down for another ``lookahead`` frames, so close peaks don't pump.
/// - Release: back towards 1 with a time constant of ``releaseSeconds``.
///
/// While no peak needs limiting the samples pass through unchanged, only delayed.
public final class PeakLimiter: @unchecked Sendable {
    /// How many frames late audio comes out: about 6 ms at 44.1 kHz.
    public static let lookahead = 256
    /// The loudest a sample comes out: about −0.5 dBFS.
    public static let ceiling: Float = 0.944
    /// How long the gain takes to come back up after a peak (the release time constant).
    public static let releaseSeconds = 0.16

    /// The most channels it handles; any past this are silent.
    public let maximumChannels: Int
    private let delay: UnsafeMutablePointer<Float>
    private var position = 0
    private var gain: Float = 1
    private var target: Float = 1
    private var step: Float = 0
    private var holdLeft = 0
    private var releaseFactor: Float

    /// A limiter for up to `maximumChannels` channels at `sampleRate`.
    public init(maximumChannels: Int, sampleRate: Double) {
        self.maximumChannels = max(maximumChannels, 1)
        delay = .allocate(capacity: Self.lookahead * self.maximumChannels)
        delay.initialize(repeating: 0, count: Self.lookahead * self.maximumChannels)
        releaseFactor = Self.releaseFactor(sampleRate: sampleRate)
    }

    deinit {
        delay.deallocate()
    }

    /// The gain it applies now: 1 while nothing is limited.
    public var currentGain: Float { gain }

    /// Matches the release time to a new sample rate.
    public func setSampleRate(_ sampleRate: Double) {
        releaseFactor = Self.releaseFactor(sampleRate: sampleRate)
    }

    /// Forgets the audio held back and the gain, for a fresh start after a format change.
    public func reset() {
        delay.update(repeating: 0, count: Self.lookahead * maximumChannels)
        position = 0
        gain = 1
        target = 1
        step = 0
        holdLeft = 0
    }

    /// Takes one frame of `channels` samples from `frame` and replaces them with the frame
    /// ``lookahead`` frames older, limited.
    public func process(_ frame: UnsafeMutablePointer<Float>, channels: Int) {
        let count = min(channels, maximumChannels)
        var peak: Float = 0
        for channel in 0..<count {
            let sample = frame[channel].isFinite ? frame[channel] : 0
            frame[channel] = sample
            peak = max(peak, abs(sample))
        }
        updateGain(peak: peak)
        let slot = delay + position * maximumChannels
        for channel in 0..<count {
            let held = slot[channel]
            slot[channel] = frame[channel]
            let limited = gain == 1 ? held : held * gain
            frame[channel] = min(max(limited, -1), 1)
        }
        for channel in count..<max(channels, count) {
            frame[channel] = 0
        }
        position = (position + 1) % Self.lookahead
    }

    /// Moves the gain one frame: down towards what the newest peak needs, held, then released.
    private func updateGain(peak: Float) {
        let needed = peak > Self.ceiling ? Self.ceiling / peak : 1
        let frames = Float(Self.lookahead)
        if needed < target {
            target = needed
            // Never slower than before, so an earlier peak still gets its gain in time.
            step = max(step, (gain - target) / frames)
        }
        if needed < 1, needed <= target {
            // This frame needs the gain where it is: hold until it has come out.
            holdLeft = Self.lookahead
        }
        if gain > target {
            gain = max(target, gain - step)
        } else if holdLeft > 0 {
            step = 0
            holdLeft -= 1
        } else if gain < 1 {
            gain = 1 - (1 - gain) * releaseFactor
            if 1 - gain < 1e-6 { gain = 1 }
            target = gain
        }
    }

    private static func releaseFactor(sampleRate: Double) -> Float {
        let rate = sampleRate.isFinite && sampleRate > 0 ? sampleRate : 48000
        return Float(exp(-1 / (releaseSeconds * rate)))
    }
}
