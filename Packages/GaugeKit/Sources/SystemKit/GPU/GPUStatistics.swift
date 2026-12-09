import CoreFoundation
import Foundation
import IOKit

/// How busy the GPU is right now, as its driver reports it, plus what the GPU is.
public struct GPUStatistics: Sendable, Equatable {
    /// The share of time the GPU was busy, 0…1.
    public let deviceUtilization: Double
    /// The share of time the renderer (fragment) stage was busy, 0…1; `nil` if not reported.
    public let rendererUtilization: Double?
    /// The share of time the tiler (vertex) stage was busy, 0…1; `nil` if not reported.
    public let tilerUtilization: Double?
    /// The GPU's name, for example "Apple M4 Max"; `nil` if not reported.
    public let model: String?
    /// The number of GPU cores; `nil` if not reported.
    public let coreCount: Int?

    /// Creates a reading.
    public init(
        deviceUtilization: Double, rendererUtilization: Double?, tilerUtilization: Double?, model: String?,
        coreCount: Int?
    ) {
        self.deviceUtilization = deviceUtilization
        self.rendererUtilization = rendererUtilization
        self.tilerUtilization = tilerUtilization
        self.model = model
        self.coreCount = coreCount
    }
}

/// Reads GPU utilisation from the `IOAccelerator` services in the IOKit registry.
///
/// Public IOKit calls only; the `PerformanceStatistics` keys are undocumented (see
/// docs/PRIVATE_APIS.md). No permission is needed.
public enum GPURegistry {
    static let serviceClass = "IOAccelerator"
    static let statisticsKey = "PerformanceStatistics"
    static let deviceKey = "Device Utilization %"
    static let rendererKey = "Renderer Utilization %"
    static let tilerKey = "Tiler Utilization %"
    static let modelKey = "model"
    static let coreCountKey = "gpu-core-count"

    /// The statistics of this Mac's GPU, or `nil` if no accelerator reports any.
    public static func read() -> GPUStatistics? {
        var iterator: io_iterator_t = IO_OBJECT_NULL
        let result = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(serviceClass), &iterator)
        guard result == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var accelerators: [[String: Any]] = []
        while case let service = IOIteratorNext(iterator), service != IO_OBJECT_NULL {
            defer { IOObjectRelease(service) }
            accelerators.append(properties(of: service))
        }
        return statistics(fromAccelerators: accelerators)
    }

    /// The busiest accelerator that reports a device utilisation (the first of equally busy
    /// ones), or `nil` if none does. Apple Silicon Macs have one.
    static func statistics(fromAccelerators accelerators: [[String: Any]]) -> GPUStatistics? {
        var busiest: GPUStatistics?
        for statistics in accelerators.compactMap(statistics(from:))
        where statistics.deviceUtilization > (busiest?.deviceUtilization ?? -1) {
            busiest = statistics
        }
        return busiest
    }

    /// The statistics in one accelerator's registry properties, or `nil` without a finite
    /// numeric "Device Utilization %". Percentages are clamped to 0…100; values of the
    /// wrong type are treated as missing.
    static func statistics(from properties: [String: Any]) -> GPUStatistics? {
        guard let performance = properties[statisticsKey] as? [String: Any],
            let device = fraction(performance[deviceKey])
        else { return nil }
        let model = (properties[modelKey] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let cores = number(properties[coreCountKey]).flatMap { (1...100_000).contains($0) ? Int($0) : nil }
        return GPUStatistics(
            deviceUtilization: device, rendererUtilization: fraction(performance[rendererKey]),
            tilerUtilization: fraction(performance[tilerKey]), model: model, coreCount: cores)
    }

    /// A percentage as a fraction clamped to 0…1, or `nil` if it isn't a finite number.
    private static func fraction(_ value: Any?) -> Double? {
        guard let percent = number(value), percent.isFinite else { return nil }
        return min(max(percent, 0), 100) / 100
    }

    /// A numeric value (but not a Boolean) as a `Double`.
    private static func number(_ value: Any?) -> Double? {
        guard let value, !(value is String), let number = value as? NSNumber,
            CFGetTypeID(number) != CFBooleanGetTypeID()
        else { return nil }
        return number.doubleValue
    }

    /// The three properties the parser needs, read one by one rather than copying the
    /// accelerator's whole (large) property table on every sample.
    private static func properties(of service: io_object_t) -> [String: Any] {
        var properties: [String: Any] = [:]
        for key in [statisticsKey, modelKey, coreCountKey] {
            let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)
            if let value = value?.takeRetainedValue() { properties[key] = value }
        }
        return properties
    }
}
