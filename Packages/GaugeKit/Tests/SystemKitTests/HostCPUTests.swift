import Foundation
import Testing

@testable import SystemKit

@Suite struct HostCPUTests {
    @Test(.tags(.hardware)) func coreCountMatchesSystem() throws {
        #expect(try HostCPU.perCoreTicks().count == ProcessInfo.processInfo.processorCount)
    }

    @Test(.tags(.hardware)) func seesOwnProcess() {
        #expect(Processes.cpuTimes().contains { $0.pid == ProcessInfo.processInfo.processIdentifier })
    }
}
