import GaugeCore
import SystemKit
import Testing

@testable import CPUFeature

@Suite @MainActor struct CPUModelTests {
    @Test func firstSampleIsBaselineSecondProducesLoad() async {
        let model = CPUModel(
            reader: FakeCPUReader([
                .success(snapshot(busy: 0, idle: 0, at: 0)), .success(snapshot(busy: 10, idle: 30, at: 1)),
            ]))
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
                .success(snapshot(busy: 0, idle: 0, at: 0)), .success(snapshot(busy: 10, idle: 10, at: 1)),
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
                .success(snapshot(busy: 0, idle: 0, at: 0)), .failure(ReadFailure()),
                .success(snapshot(busy: 5, idle: 5, at: 2)),
            ]))
        await model.sample()
        await model.sample()
        await model.sample()
        #expect(model.status == .ok)
        #expect(model.load?.total == 0.5)
    }

    @Test func historyIsBoundedByCapacity() async {
        let results = (0..<5).map {
            Result<CPUSnapshot, any Error>.success(snapshot(busy: UInt32($0), idle: 0, at: $0))
        }
        let model = CPUModel(reader: FakeCPUReader(results), historyCapacity: 2)
        for _ in results { await model.sample() }
        #expect(model.history.count == 2)
    }

    @Test func outOfOrderSnapshotIsIgnored() async {
        let model = CPUModel(
            reader: FakeCPUReader([
                .success(snapshot(busy: 0, idle: 0, at: 0)), .success(snapshot(busy: 10, idle: 10, at: 2)),
                // Older than the previous snapshot: comparing would yield huge wrapped deltas.
                .success(snapshot(busy: 5, idle: 5, at: 1)),
                // Same instant as the previous snapshot: no interval to measure.
                .success(snapshot(busy: 20, idle: 20, at: 2)),
            ]))
        await model.sample()
        await model.sample()
        let good = model.load
        await model.sample()
        await model.sample()
        #expect(model.load == good)
        #expect(model.history.elements == [0.5])
        #expect(model.status == .ok)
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
}
