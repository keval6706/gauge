/// A four-character SMC key or type code, stored as a big-endian `UInt32`.
public struct SMCKey: Hashable, Sendable, CustomStringConvertible {
    /// The four ASCII bytes packed big-endian.
    public let rawValue: UInt32

    /// Creates a key from its packed representation.
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// Creates a key from exactly four ASCII characters; returns nil otherwise.
    public init?(_ string: String) {
        let bytes = Array(string.utf8)
        guard bytes.count == 4, bytes.allSatisfy({ $0 < 0x80 }) else { return nil }
        self.rawValue = bytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    /// The key as a four-character string.
    public var description: String {
        String(bigEndianBytes.map { Character(Unicode.Scalar($0)) })
    }

    /// The four bytes, most significant first; lossless for any raw value.
    var bigEndianBytes: [UInt8] {
        (0..<4).map { UInt8(truncatingIfNeeded: rawValue >> UInt32(24 - 8 * $0)) }
    }
}
