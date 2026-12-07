/// A raw value read from the SMC together with its key and type code.
public struct SMCValue: Sendable {
    /// The key that was read.
    public let key: SMCKey
    /// The SMC data type code, e.g. `flt ` or `ui32`.
    public let type: SMCKey
    /// The raw value bytes, exactly as many as the key's reported size (max 32).
    public let bytes: [UInt8]

    /// The value decoded as a number, or nil if the type is not numeric.
    public var number: Double? {
        SMCValueDecoder.decode(type: type, bytes: bytes, size: bytes.count)
    }
}
