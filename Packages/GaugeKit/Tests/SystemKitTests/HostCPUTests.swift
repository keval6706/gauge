import Foundation
import Testing

@testable import SystemKit

/// Mach and libproc work on CI virtual machines, so these are not tagged `.hardware`.
@Suite struct HostCPUTests {
    @Test func coreCountMatchesSystem() throws {
        #expect(try HostCPU.perCoreTicks().count == ProcessInfo.processInfo.processorCount)
    }

    @Test func seesOwnProcess() {
        #expect(Processes.cpuTimes().contains { $0.pid == ProcessInfo.processInfo.processIdentifier })
    }
}
