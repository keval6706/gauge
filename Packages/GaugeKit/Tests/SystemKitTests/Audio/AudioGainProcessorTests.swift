import CoreAudio
import Testing

@testable import SystemKit

/// Builds interleaved Float32 buffer lists and reads them back.
private final class Buffers {
    let list: UnsafeMutableAudioBufferListPointer
    private var storage: [UnsafeMutablePointer<Float>] = []

    /// One buffer per entry of `channels`, each `frames` frames long, filled with `values`
    /// (frame-major, repeated) or zero.
    init(channels: [Int], frames: Int, values: [Float] = [0]) {
        list = AudioBufferList.allocate(maximumBuffers: channels.count)
        for (index, count) in channels.enumerated() {
            let samples = frames * count
            let data = UnsafeMutablePointer<Float>.allocate(capacity: samples)
            for sample in 0..<samples { data[sample] = values[sample % values.count] }
            storage.append(data)
            list[index] = AudioBuffer(
                mNumberChannels: UInt32(count), mDataByteSize: UInt32(samples * MemoryLayout<Float>.size),
                mData: UnsafeMutableRawPointer(data))
        }
    }

    func samples(_ buffer: Int) -> [Float] {
        let count = Int(list[buffer].mDataByteSize) / MemoryLayout<Float>.size
        return Array(UnsafeBufferPointer(start: storage[buffer], count: count))
    }

    deinit {
        for data in storage { data.deallocate() }
        free(list.unsafeMutablePointer)
    }
}

struct AudioGainProcessorTests {
    @Test func unityGainCopiesTheAudio() {
        let input = Buffers(channels: [2], frames: 4, values: [0.1, -0.2])
        let output = Buffers(channels: [2], frames: 4)
        var processor = AudioGainProcessor(gain: 1)
        processor.process(input: input.list, output: output.list, target: 1)
        #expect(output.samples(0) == input.samples(0))
    }

    @Test func gainRampsAcrossTheBufferThenHolds() {
        let input = Buffers(channels: [1], frames: 4, values: [0.5])
        let output = Buffers(channels: [1], frames: 4)
        var processor = AudioGainProcessor(gain: 1)
        processor.process(input: input.list, output: output.list, target: 0)
        #expect(output.samples(0) == [0.5, 0.375, 0.25, 0.125])
        #expect(processor.currentGain == 0)
        processor.process(input: input.list, output: output.list, target: 0)
        #expect(output.samples(0) == [0, 0, 0, 0])
    }

    @Test func boostIsLimitedBelowFullScale() {
        let input = Buffers(channels: [1], frames: 2, values: [0.8])
        let output = Buffers(channels: [1], frames: 2)
        var processor = AudioGainProcessor(gain: 2)
        processor.process(input: input.list, output: output.list, target: 2)
        #expect(output.samples(0).allSatisfy { $0 > AudioGainProcessor.limiterThreshold && $0 < 1 })
    }

    @Test func theLimiterLeavesQuietSamplesAlone() {
        #expect(AudioGainProcessor.limit(0.5) == 0.5)
        #expect(AudioGainProcessor.limit(-0.9) == -0.9)
        #expect(AudioGainProcessor.limit(-3) < -0.9)
        #expect(AudioGainProcessor.limit(-3) >= -1)
        #expect(AudioGainProcessor.limit(50) <= 1)
        #expect(AudioGainProcessor.limit(.nan) == 0)
    }

    @Test func stereoFillsEveryOutputChannelByWrapping() {
        let input = Buffers(channels: [2], frames: 1, values: [0.1, 0.2])
        let output = Buffers(channels: [4], frames: 1)
        var processor = AudioGainProcessor(gain: 1)
        processor.process(input: input.list, output: output.list, target: 1)
        #expect(output.samples(0) == [0.1, 0.2, 0.1, 0.2])
    }

    @Test func channelsMapAcrossSeparateBuffers() {
        let input = Buffers(channels: [2], frames: 2, values: [0.1, 0.2])
        let output = Buffers(channels: [1, 1], frames: 2)
        var processor = AudioGainProcessor(gain: 1)
        processor.process(input: input.list, output: output.list, target: 1)
        #expect(output.samples(0) == [0.1, 0.1])
        #expect(output.samples(1) == [0.2, 0.2])
    }

    @Test func outputFramesPastTheInputAreSilent() {
        let input = Buffers(channels: [1], frames: 2, values: [0.5])
        let output = Buffers(channels: [1], frames: 4, values: [9])
        var processor = AudioGainProcessor(gain: 1)
        processor.process(input: input.list, output: output.list, target: 1)
        #expect(output.samples(0) == [0.5, 0.5, 0, 0])
    }

    @Test func noInputIsSilence() {
        let input = Buffers(channels: [0], frames: 0)
        let output = Buffers(channels: [2], frames: 2, values: [9])
        var processor = AudioGainProcessor(gain: 1)
        processor.process(input: input.list, output: output.list, target: 1)
        #expect(output.samples(0) == [0, 0, 0, 0])
    }
}
