import Foundation
import Testing

@testable import MemoryFeature

/// Mach and sysctl work on CI virtual machines, so this is not tagged `.hardware`.
@Suite struct SystemMemoryReaderTests {
    @Test func realReaderIsPlausible() throws {
        let snapshot = try SystemMemoryReader().read(includeProcesses: false)
        let usage = memoryUsage(from: snapshot.statistics, physicalBytes: snapshot.physicalBytes)
        #expect((0...1).contains(usage.usedFraction))
        #expect(snapshot.physicalBytes == ProcessInfo.processInfo.physicalMemory)
        #expect(snapshot.processes.isEmpty)
    }
}
