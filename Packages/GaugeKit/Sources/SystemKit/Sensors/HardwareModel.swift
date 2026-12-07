import Darwin
import Foundation

/// The Mac's model identifier, such as `Mac16,5`.
public enum HardwareModel {
    /// The value of the `hw.model` sysctl, or `nil` if it can't be read.
    public static func identifier() -> String? {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        guard let model = String(bytes: bytes, encoding: .utf8), !model.isEmpty else { return nil }
        return model
    }
}
