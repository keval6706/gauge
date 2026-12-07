/// Finds and reads the SMC's temperature keys (numeric keys whose name starts with "T").
public enum SMCTemperatures {
    /// The SMC types temperature keys use on Apple Silicon.
    static let numericTypes: Set<String> = ["flt ", "ioft", "sp78"]

    private static let temperaturePrefix: Character = "T"

    /// Every temperature key, in SMC table order.
    ///
    /// Enumerates the whole key table, which takes thousands of SMC calls, so call it
    /// once and keep the result. Keys that can't be read are skipped.
    /// - Throws: A `SystemKitError` if the key table itself can't be enumerated.
    public static func discoverKeys(using smc: SMCConnection) throws -> [SMCKey] {
        try smc.allKeys().filter { key in
            guard key.description.first == temperaturePrefix, let value = try? smc.read(key) else { return false }
            return isTemperatureKey(key, type: value.type)
        }
    }

    /// The current value in °C of each of `keys`; keys that fail to read or decode are left out.
    public static func read(_ keys: [SMCKey], using smc: SMCConnection) -> [SMCKey: Double] {
        var values: [SMCKey: Double] = [:]
        for key in keys {
            guard let number = try? smc.read(key).number else { continue }
            values[key] = number
        }
        return values
    }

    /// Whether `key` of SMC type `type` is a temperature: its name starts with "T" and
    /// its type is one of ``numericTypes``.
    static func isTemperatureKey(_ key: SMCKey, type: SMCKey) -> Bool {
        key.description.first == temperaturePrefix && numericTypes.contains(type.description)
    }
}
