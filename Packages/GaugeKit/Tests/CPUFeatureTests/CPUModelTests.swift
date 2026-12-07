import GaugeCore
import SystemKit
import Testing
import os

@testable import CPUFeature

private struct ReadFailure: Error {}

/// A reader that returns scripted results in order, then fails once exhausted.
private final class FakeCPUReader: CPUReading {
    private let script: OSAllocatedUnfairLock<[Result<CPUSnapshot, any Error>]>
    private let includeProcessesLog = OSAllocatedUnfairLock<[Bool]>(initialState: [])

    init(_ results: [Result<CPUSnapshot, any Error>]) {
        script = OSAllocatedUnfairLock(initialState: results)
    }

    /// The `includeProcesses` argument of every read so far.
    var includeProcessesRequests: [Bool] { includeProcessesLog.withLock { $0 } }

    func read(includeProcesses: Bool) throws -> CPUSnapshot {
        includeProcessesLog.withLock { $0.append(includeProcesses) }
        let next = script.withLock { $0.isEmpty ? nil : $0.removeFirst() }
        guard let next else { throw ReadFailure() }
        return try next.get()
    }
}

/// A fixed reference time, so snapshot timestamps differ by exactly `at` seconds.
private let origin = ContinuousClock.Instant.now

private func snapshot(busy: UInt32, idle: UInt32, processes: [ProcessCPUTime] = [], at seconds: Int = 0)
    -> CPUSnapshot
{
    CPUSnapshot(
        cores: [CPUTicks(user: busy, system: 0, idle: idle, nice: 0)],
        processes: processes,
        timestamp: origin + .seconds(seconds))
}

@Suite @MainActor struct CPUModelTests {
    @Test func firstSampleIsBaselineSecondProducesLoad() async {
        let model = CPUModel(
            reader: FakeCPUReader([.success(snapshot(busy: 0, idle: 0)), .success(snapshot(busy: 10, idle: 30))]))
        await model.sample()
        #expect(model.load == nil)
        #expect(model.history.count == 0)
        #expect(model.status == .ok)

        await model.sample()
        #expect(model.load?.total == 0.25)
        #expect(model.history.count == 1)
        #expect(model.history.last == 0.25)
        #expect(model.status == .ok)
    }

    @Test func readerFailureMarksStaleThenUnavailable() async {
        let model = CPUModel(
            reader: FakeCPUReader([
                .success(snapshot(busy: 0, idle: 0)), .success(snapshot(busy: 10, idle: 10)),
                .failure(ReadFailure()), .failure(ReadFailure()), .failure(ReadFailure()),
            ]))
        await model.sample()
        await model.sample()
        let good = model.load

        await model.sample()
        #expect(model.status == .stale)
        #expect(model.load == good)
        #expect(model.displayedLoad == good)

        await model.sample()
        #expect(model.status == .stale)
        await model.sample()
        #expect(model.status == .unavailable)
        #expect(model.displayedLoad == nil)
    }

    @Test func failureBeforeAnySuccessIsUnavailable() async {
        let model = CPUModel(reader: FakeCPUReader([.failure(ReadFailure())]))
        await model.sample()
        #expect(model.status == .unavailable)
        #expect(model.load == nil)
    }

    @Test func successAfterFailuresRecovers() async {
        let model = CPUModel(
            reader: FakeCPUReader([
                .success(snapshot(busy: 0, idle: 0)), .failure(ReadFailure()), .success(snapshot(busy: 5, idle: 5)),
            ]))
        await model.sample()
        await model.sample()
        await model.sample()
        #expect(model.status == .ok)
        #expect(model.load?.total == 0.5)
    }

    @Test func historyIsBoundedByCapacity() async {
        let results = (0..<5).map { Result<CPUSnapshot, any Error>.success(snapshot(busy: UInt32($0), idle: 0)) }
        let model = CPUModel(reader: FakeCPUReader(results), historyCapacity: 2)
        for _ in results { await model.sample() }
        #expect(model.history.count == 2)
    }

    @Test func includeProcessesIsPassedToReaderAndRanksProcesses() async {
        let before = [ProcessCPUTime(pid: 7, name: "busy", cpuTimeNanos: 0)]
        let after = [ProcessCPUTime(pid: 7, name: "busy", cpuTimeNanos: 1_000_000_000)]
        let reader = FakeCPUReader([
            .success(snapshot(busy: 0, idle: 0, processes: before, at: 0)),
            .success(snapshot(busy: 1, idle: 1, processes: after, at: 2)),
        ])
        let model = CPUModel(reader: reader)
        model.includeProcesses = true
        await model.sample()
        await model.sample()
        #expect(reader.includeProcessesRequests == [true, true])
        #expect(model.topProcesses == [ProcessUsage(pid: 7, name: "busy", fraction: 0.5)])
    }

    @Test func featureTogglesProcessSamplingWithDetailVisibility() {
        let feature = CPUFeature(reader: FakeCPUReader([]))
        #expect(feature.model.includeProcesses == false)
        feature.detailDidOpen()
        #expect(feature.model.includeProcesses == true)
        feature.detailDidClose()
        #expect(feature.model.includeProcesses == false)
        #expect(feature.menuBarItems.map(\.id) == ["cpu"])
        #expect(feature.menuBarItems.first?.supportedStyles == [.value, .graph, .ring, .bar])
    }
}
