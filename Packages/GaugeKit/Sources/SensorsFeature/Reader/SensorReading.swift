import GaugeCore
import SystemKit
import os

/// One labelled temperature sensor.
public struct Sensor: Identifiable, Sendable, Equatable {
    /// The source and raw name, unique per sensor, for example `"hid:PMU tdie1"` or `"smc:TB0T"`.
    public let id: String
    /// The HID product name or SMC key.
    public let rawKey: String
    /// Where the reading comes from.
    public let source: SensorSource
    /// The user-facing name, already localized, for example "CPU Die 1".
    public let label: String
    /// What the sensor measures.
    public let category: SensorCategory
    /// The reading in °C.
    public let celsius: Double

    /// Creates a sensor.
    public init(
        id: String, rawKey: String, source: SensorSource, label: String, category: SensorCategory, celsius: Double
    ) {
        self.id = id
        self.rawKey = rawKey
        self.source = source
        self.label = label
        self.category = category
        self.celsius = celsius
    }
}

/// What this Mac can report, checked once when the feature starts.
public struct SensorInventory: Sendable, Equatable {
    /// Whether any temperature source (HID sensors or the SMC) exists.
    public let hasTemperatures: Bool
    /// The number of fans; 0 on fanless Macs.
    public let fanCount: Int

    /// Creates an inventory.
    public init(hasTemperatures: Bool, fanCount: Int) {
        self.hasTemperatures = hasTemperatures
        self.fanCount = fanCount
    }
}

/// Every sensor and fan reading taken at one instant.
public struct SensorSnapshot: Sendable, Equatable {
    /// Labelled sensors in display order.
    public let sensors: [Sensor]
    /// Every fan, by index.
    public let fans: [FanReading]
    /// When the snapshot was taken.
    public let timestamp: ContinuousClock.Instant

    /// Creates a snapshot.
    public init(sensors: [Sensor], fans: [FanReading], timestamp: ContinuousClock.Instant) {
        self.sensors = sensors
        self.fans = fans
        self.timestamp = timestamp
    }
}

/// A source of sensor snapshots, so tests can substitute a scripted reader.
/// Implementations may block; callers run them off the main actor.
public protocol SensorReading: Sendable {
    /// What the Mac can report. May block; the monitor calls it once.
    func inventory() -> SensorInventory
    /// Reads the sensors: every one when `includeAll` is true, otherwise at least the
    /// CPU, GPU and SoC sensors the menu bar needs.
    func read(includeAll: Bool) throws -> SensorSnapshot
}

/// Why a read produced nothing.
enum SensorReadError: Error {
    /// Neither a temperature sensor nor a fan could be read.
    case noSensors
}

/// Reads HID temperature sensors, SMC temperature keys and SMC fans through `SystemKit`.
public final class SystemSensorReader: SensorReading {
    private struct State {
        var didOpenSMC = false
        var smc: SMCConnection?
        var smcKeys: [String]?
        var didLogFanFailure = false
    }

    private static let logger = Log.logger(category: "sensors")

    private let labeller: SensorLabeller
    private let state = OSAllocatedUnfairLock(initialState: State())

    /// Creates a reader labelling sensors with the bundled table for this Mac's model.
    public convenience init() {
        self.init(labeller: .bundled(model: HardwareModel.identifier()))
    }

    /// Creates a reader labelling sensors with `labeller`.
    init(labeller: SensorLabeller) {
        self.labeller = labeller
    }

    /// Whether any temperature source exists, and how many fans the SMC reports.
    public func inventory() -> SensorInventory {
        let smc = connection()
        return SensorInventory(
            hasTemperatures: !HIDSensors.temperatures().isEmpty || smc != nil,
            fanCount: smc.map(SMCFans.count) ?? 0)
    }

    /// Reads HID sensors, the SMC keys `includeAll` calls for, and the fans.
    /// - Throws: `SensorReadError.noSensors` when there is neither a sensor nor a fan.
    public func read(includeAll: Bool) throws -> SensorSnapshot {
        let hid = HIDSensors.temperatures()
        let smc = connection()
        let smcValues = smc.map { readTemperatures($0, includeAll: includeAll) } ?? [:]
        let fans = smc.map(readFans) ?? []
        let sensors = makeSensors(hid: hid, smc: smcValues, labeller: labeller)
        guard !sensors.isEmpty || !fans.isEmpty else { throw SensorReadError.noSensors }
        return SensorSnapshot(sensors: sensors, fans: fans, timestamp: .now)
    }

    /// The SMC connection, opened on first use. If it can't be opened, logs once and
    /// returns `nil` from then on, so the reader uses HID sensors only.
    private func connection() -> SMCConnection? {
        state.withLock { state in
            if !state.didOpenSMC {
                state.didOpenSMC = true
                do {
                    state.smc = try SMCConnection()
                } catch {
                    Self.logger.error(
                        "SMC unavailable, using HID sensors only: \(String(describing: error), privacy: .public)")
                }
            }
            return state.smc
        }
    }

    private func readTemperatures(_ smc: SMCConnection, includeAll: Bool) -> [String: Double] {
        let keys = smcKeysToRead(discovered: discoveredKeys(smc), labeller: labeller, includeAll: includeAll)
        let values = SMCTemperatures.read(keys.compactMap(SMCKey.init), using: smc)
        return Dictionary(uniqueKeysWithValues: values.map { ($0.key.description, $0.value) })
    }

    /// The SMC's temperature keys, discovered on the first read and kept. Discovery walks
    /// the whole key table once (well under a second); holding the lock meanwhile keeps a
    /// concurrent read from walking it twice.
    private func discoveredKeys(_ smc: SMCConnection) -> [String] {
        state.withLock { state in
            if let keys = state.smcKeys { return keys }
            let keys: [String]
            do {
                keys = try SMCTemperatures.discoverKeys(using: smc).map(\.description)
            } catch {
                Self.logger.error("Can't list SMC temperature keys: \(String(describing: error), privacy: .public)")
                keys = []
            }
            state.smcKeys = keys
            return keys
        }
    }

    /// Every fan, or none if a fan key can't be read (logged once).
    private func readFans(_ smc: SMCConnection) -> [FanReading] {
        do {
            return try SMCFans.read(using: smc)
        } catch {
            let isFirst = state.withLock { state in
                defer { state.didLogFanFailure = true }
                return !state.didLogFanFailure
            }
            if isFirst {
                Self.logger.error("Can't read fans: \(String(describing: error), privacy: .public)")
            }
            return []
        }
    }
}
