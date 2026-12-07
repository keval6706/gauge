/// One fan's current speed and the range the SMC lets it run in.
public struct FanReading: Sendable, Equatable {
    /// The fan's index in the SMC, counted from 0.
    public let index: Int
    /// The current speed in revolutions per minute; 0 while the fan is stopped.
    public let rpm: Double
    /// The slowest speed the fan runs at while spinning.
    public let minimumRPM: Double
    /// The fastest speed the fan can run at.
    public let maximumRPM: Double

    /// Creates a reading.
    public init(index: Int, rpm: Double, minimumRPM: Double, maximumRPM: Double) {
        self.index = index
        self.rpm = rpm
        self.minimumRPM = minimumRPM
        self.maximumRPM = maximumRPM
    }
}

/// Reads fan speeds from the SMC (`FNum` and the `F<n>Ac`, `F<n>Mn`, `F<n>Mx` keys).
public enum SMCFans {
    /// Fan key names hold a single digit, so the SMC can describe at most ten fans.
    static let maximumFanCount = 10

    private static let fanCountKey = SMCKey(rawValue: 0x464e_756d)  // "FNum"

    /// The number of fans, or 0 on fanless Macs and when `FNum` can't be read.
    public static func count(using smc: SMCConnection) -> Int {
        fanCount(fromFNum: try? smc.read(fanCountKey).number)
    }

    /// Reads every fan's speed and range.
    /// - Throws: The first `SystemKitError` from a fan key that can't be read or decoded.
    public static func read(using smc: SMCConnection) throws -> [FanReading] {
        try (0..<count(using: smc)).map { index in
            let keys = keys(forFan: index)
            return FanReading(
                index: index, rpm: try number(keys.actual, smc), minimumRPM: try number(keys.minimum, smc),
                maximumRPM: try number(keys.maximum, smc))
        }
    }

    // swiftlint:disable large_tuple
    /// The `flt ` keys holding fan `index`'s current, minimum and maximum speed.
    static func keys(forFan index: Int) -> (actual: SMCKey, minimum: SMCKey, maximum: SMCKey) {
        func key(_ suffix: String) -> SMCKey {
            // Four ASCII characters for any single-digit index, so the initialiser can't fail.
            SMCKey("F\(index)\(suffix)") ?? SMCKey(rawValue: 0)
        }
        return (key("Ac"), key("Mn"), key("Mx"))
    }
    // swiftlint:enable large_tuple

    /// The fan count an `FNum` value describes, clamped to what the key names can address.
    static func fanCount(fromFNum value: Double?) -> Int {
        guard let value, value.isFinite, value > 0 else { return 0 }
        return min(Int(value), maximumFanCount)
    }

    private static func number(_ key: SMCKey, _ smc: SMCConnection) throws -> Double {
        guard let number = try smc.read(key).number else { throw SystemKitError.keyNotFound(key.description) }
        return number
    }
}
