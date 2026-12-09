import CPUFeature
import SystemKit
import os

/// A GPU reader that returns whatever `statistics` currently holds; `nil` means no GPU.
final class FakeGPUReader: GPUReading {
    private let current: OSAllocatedUnfairLock<GPUStatistics?>

    init(_ statistics: GPUStatistics?) {
        current = OSAllocatedUnfairLock(initialState: statistics)
    }

    /// What the next read returns.
    var statistics: GPUStatistics? {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }

    func read() -> GPUStatistics? { statistics }
}

/// GPU statistics with `utilization` of the device busy, on a 32-core "Apple M4 Max".
func gpu(_ utilization: Double, model: String? = "Apple M4 Max", cores: Int? = 32) -> GPUStatistics {
    GPUStatistics(
        deviceUtilization: utilization, rendererUtilization: nil, tilerUtilization: nil, model: model,
        coreCount: cores)
}
