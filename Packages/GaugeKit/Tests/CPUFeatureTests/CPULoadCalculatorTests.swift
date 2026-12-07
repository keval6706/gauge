import SystemKit
import Testing

@testable import CPUFeature

@Suite struct CPULoadCalculatorTests {
    @Test func computesLoad() {
        let a = [CPUTicks(user: 100, system: 50, idle: 850, nice: 0)]
        let b = [CPUTicks(user: 150, system: 100, idle: 950, nice: 0)]
        let l = cpuLoad(from: a, to: b)
        #expect(l.total == 0.5)
        #expect(l.user == 0.25)
        #expect(l.system == 0.25)
        #expect(l.perCore == [0.5])
    }

    @Test func niceTicksCountAsUser() {
        let a = [CPUTicks(user: 0, system: 0, idle: 0, nice: 0)]
        let b = [CPUTicks(user: 10, system: 0, idle: 20, nice: 10)]
        let l = cpuLoad(from: a, to: b)
        #expect(l.total == 0.5)
        #expect(l.user == 0.5)
    }

    @Test func totalAggregatesAllCores() {
        let a = [CPUTicks(user: 0, system: 0, idle: 0, nice: 0), CPUTicks(user: 0, system: 0, idle: 0, nice: 0)]
        let b = [CPUTicks(user: 10, system: 0, idle: 0, nice: 0), CPUTicks(user: 0, system: 0, idle: 10, nice: 0)]
        let l = cpuLoad(from: a, to: b)
        #expect(l.perCore == [1, 0])
        #expect(l.total == 0.5)
    }

    @Test func wrappedCountersProduceValidLoad() {
        let a = [CPUTicks(user: .max - 9, system: 0, idle: 0, nice: 0)]
        let b = [CPUTicks(user: 10, system: 0, idle: 20, nice: 0)]
        #expect(cpuLoad(from: a, to: b).total == 0.5)  // 20 user, 20 idle
    }

    @Test func zeroElapsedTicksIsZeroLoad() {
        let a = [CPUTicks(user: 5, system: 5, idle: 5, nice: 0)]
        let l = cpuLoad(from: a, to: a)
        #expect(l.total == 0)
        #expect(!l.total.isNaN)
        #expect(l.perCore == [0])
    }

    @Test func mismatchedCoreCountsUseCommonCores() {
        let a = [CPUTicks(user: 0, system: 0, idle: 0, nice: 0)]
        let b = [
            CPUTicks(user: 10, system: 0, idle: 10, nice: 0), CPUTicks(user: 99, system: 0, idle: 0, nice: 0),
        ]
        #expect(cpuLoad(from: a, to: b).perCore == [0.5])
    }

    @Test func newAndExitedProcessesAreIgnored() {
        let a = [
            ProcessCPUTime(pid: 1, name: "a", cpuTimeNanos: 0), ProcessCPUTime(pid: 2, name: "b", cpuTimeNanos: 0),
            ProcessCPUTime(pid: 4, name: "old", cpuTimeNanos: 500),
        ]
        let b = [
            ProcessCPUTime(pid: 1, name: "a", cpuTimeNanos: 1_000),
            ProcessCPUTime(pid: 3, name: "new", cpuTimeNanos: 9_000),
            ProcessCPUTime(pid: 4, name: "reused", cpuTimeNanos: 9_000),
            ProcessCPUTime(pid: 2, name: "b", cpuTimeNanos: 500),
        ]
        let top = topProcesses(from: a, to: b, elapsedNanos: 1_000, limit: 5)
        #expect(top.map(\.pid) == [1, 2])
        #expect(top[0].fraction == 1.0)
        #expect(top[1].fraction == 0.5)
    }

    @Test func processCounterGoingBackwardsIsSkipped() {
        let a = [ProcessCPUTime(pid: 1, name: "a", cpuTimeNanos: 500)]
        let b = [ProcessCPUTime(pid: 1, name: "a", cpuTimeNanos: 100)]
        #expect(topProcesses(from: a, to: b, elapsedNanos: 1_000, limit: 5).isEmpty)
    }

    @Test func topProcessesRespectsLimitAndZeroElapsed() {
        let a = (1...3).map { ProcessCPUTime(pid: $0, name: "p\($0)", cpuTimeNanos: 0) }
        let b = (1...3).map { ProcessCPUTime(pid: $0, name: "p\($0)", cpuTimeNanos: UInt64($0) * 100) }
        #expect(topProcesses(from: a, to: b, elapsedNanos: 1_000, limit: 2).map(\.pid) == [3, 2])
        #expect(topProcesses(from: a, to: b, elapsedNanos: 0, limit: 2).isEmpty)
        #expect(topProcesses(from: a, to: b, elapsedNanos: 1_000, limit: 0).isEmpty)
    }

    @Test func elapsedNanosecondsClampsNegativeDurations() {
        #expect(nanoseconds(in: .milliseconds(1_500)) == 1_500_000_000)
        #expect(nanoseconds(in: .zero) == 0)
        #expect(nanoseconds(in: .seconds(-1)) == 0)
    }
}
