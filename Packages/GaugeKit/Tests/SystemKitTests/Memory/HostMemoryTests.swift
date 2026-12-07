import Foundation
import Testing

@testable import SystemKit

/// Mach, sysctl and libproc work on CI virtual machines, so these are not tagged `.hardware`.
@Suite struct HostMemoryTests {
    @Test func statisticsArePlausible() throws {
        let stats = try HostMemory.statistics()
        #expect([4096, 16384].contains(stats.pageSize))
        #expect(stats.wiredPages > 0)
        #expect(
            (stats.wiredPages + stats.compressorPages) * stats.pageSize <= ProcessInfo.processInfo.physicalMemory)
    }

    @Test func swapUsedNeverExceedsTotal() throws {
        let swap = try HostMemory.swapUsage()
        #expect(swap.usedBytes <= swap.totalBytes)
    }

    @Test func pressureLevelIsAKernelValue() throws {
        #expect([1, 2, 4].contains(try HostMemory.pressureLevel()))
    }

    @Test func footprintsIncludeThisProcess() {
        let mine = Processes.memoryFootprints().first { $0.pid == getpid() }
        #expect((mine?.bytes ?? 0) > 0)
        #expect(mine?.name.isEmpty == false)
    }
}
