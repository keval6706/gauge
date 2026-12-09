import Foundation
import Testing

@testable import SystemKit

/// An accelerator's registry properties as Apple Silicon reports them.
private func accelerator(
    device: Any? = 23, renderer: Any? = 21, tiler: Any? = 9, model: Any? = "Apple M4 Max", cores: Any? = 32
) -> [String: Any] {
    var statistics: [String: Any] = ["Alloc system memory": 5_226_725_376]
    statistics["Device Utilization %"] = device
    statistics["Renderer Utilization %"] = renderer
    statistics["Tiler Utilization %"] = tiler
    var properties: [String: Any] = ["PerformanceStatistics": statistics]
    properties["model"] = model
    properties["gpu-core-count"] = cores
    return properties
}

@Suite struct GPUStatisticsTests {
    @Test func readsUtilizationModelAndCoreCount() {
        let statistics = GPURegistry.statistics(from: accelerator())
        #expect(
            statistics
                == GPUStatistics(
                    deviceUtilization: 0.23, rendererUtilization: 0.21, tilerUtilization: 0.09,
                    model: "Apple M4 Max", coreCount: 32))
    }

    @Test func acceptsFloatingPointPercentages() {
        let statistics = GPURegistry.statistics(from: accelerator(device: 42.5))
        #expect(statistics?.deviceUtilization == 0.425)
    }

    @Test func rendererTilerModelAndCoresAreOptional() {
        let statistics = GPURegistry.statistics(
            from: accelerator(renderer: nil, tiler: nil, model: nil, cores: nil))
        #expect(
            statistics
                == GPUStatistics(
                    deviceUtilization: 0.23, rendererUtilization: nil, tilerUtilization: nil, model: nil,
                    coreCount: nil))
    }

    @Test func withoutDeviceUtilizationThereAreNoStatistics() {
        #expect(GPURegistry.statistics(from: accelerator(device: nil)) == nil)
        #expect(GPURegistry.statistics(from: ["model": "Apple M4 Max", "gpu-core-count": 32]) == nil)
        #expect(GPURegistry.statistics(from: [:]) == nil)
    }

    @Test func wrongTypesAreIgnored() {
        #expect(GPURegistry.statistics(from: accelerator(device: "23")) == nil)
        #expect(GPURegistry.statistics(from: accelerator(device: true)) == nil)
        #expect(GPURegistry.statistics(from: ["PerformanceStatistics": "busy"]) == nil)
        let statistics = GPURegistry.statistics(from: accelerator(renderer: "21", tiler: [9], model: 4, cores: "32"))
        #expect(statistics?.deviceUtilization == 0.23)
        #expect(statistics?.rendererUtilization == nil)
        #expect(statistics?.tilerUtilization == nil)
        #expect(statistics?.model == nil)
        #expect(statistics?.coreCount == nil)
    }

    @Test func outOfRangePercentagesAreClamped() {
        let high = GPURegistry.statistics(from: accelerator(device: 140, renderer: -5, tiler: 100))
        #expect(high?.deviceUtilization == 1)
        #expect(high?.rendererUtilization == 0)
        #expect(high?.tilerUtilization == 1)
        #expect(GPURegistry.statistics(from: accelerator(device: Double.nan)) == nil)
        #expect(GPURegistry.statistics(from: accelerator(device: Double.infinity)) == nil)
    }

    @Test func emptyModelAndNonPositiveCoreCountAreUnknown() {
        let statistics = GPURegistry.statistics(from: accelerator(model: "", cores: 0))
        #expect(statistics?.model == nil)
        #expect(statistics?.coreCount == nil)
    }

    @Test func theBusiestOfSeveralAcceleratorsWins() {
        let accelerators = [
            ["model": "No statistics"],
            accelerator(device: 10, model: "Idle GPU"),
            accelerator(device: 60, model: "Busy GPU"),
            accelerator(device: 60, model: "Equally busy GPU"),
        ]
        let statistics = GPURegistry.statistics(fromAccelerators: accelerators)
        #expect(statistics?.model == "Busy GPU")
        #expect(statistics?.deviceUtilization == 0.6)
        #expect(GPURegistry.statistics(fromAccelerators: []) == nil)
        #expect(GPURegistry.statistics(fromAccelerators: [["model": "No statistics"]]) == nil)
    }

    @Test(.tags(.hardware), .disabled(if: skipHardware)) func readsThisMacsGPU() {
        let statistics = GPURegistry.read()
        #expect(statistics != nil)
        if let statistics {
            #expect((0...1).contains(statistics.deviceUtilization))
        }
    }
}
