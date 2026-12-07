// Port of the reverse-engineered AppleSMC value formats (from the smcdump prototype).
// Hand-written because no maintained Swift library exists for this (SMCKit was last
// updated in 2020).

/// Decodes raw SMC value bytes into numbers according to the SMC type code.
public enum SMCValueDecoder {
    /// Decodes `bytes` of the given SMC `type` and `size`; nil if unsupported or malformed.
    public static func decode(type: SMCKey, bytes: [UInt8], size: Int) -> Double? {
        guard size >= 0, bytes.count >= size else { return nil }
        let chars = Array(type.description.utf8)
        guard chars.count == 4 else { return nil }
        switch type.description {
        case "flt ":
            guard size == 4 else { return nil }
            return Double(Float(bitPattern: UInt32(littleEndian: littleEndian(bytes, 4))))
        case "ioft":
            guard size == 8 else { return nil }
            let raw = (0..<8).reduce(UInt64(0)) { $0 | (UInt64(bytes[$1]) << UInt64(8 * $1)) }
            return Double(raw) / 65536.0
        case "flag":
            return size == 1 ? Double(bytes[0]) : nil
        default:
            return decodeFixedPoint(chars, bytes: bytes, size: size)
        }
    }

    /// Decodes the integer and fixed-point families (`ui*`, `si*`, `sp*`, `fp*`).
    private static func decodeFixedPoint(_ chars: [UInt8], bytes: [UInt8], size: Int) -> Double? {
        switch (chars[0], chars[1]) {
        case (UInt8(ascii: "u"), UInt8(ascii: "i")):
            guard (1...4).contains(size) else { return nil }
            return Double(bigEndian(bytes, size))
        case (UInt8(ascii: "s"), UInt8(ascii: "i")):
            guard (1...4).contains(size) else { return nil }
            let shift = UInt32(32 - size * 8)
            return Double(Int32(bitPattern: bigEndian(bytes, size) << shift) >> Int32(shift))
        case (UInt8(ascii: "s"), UInt8(ascii: "p")):
            guard size == 2, let frac = hexDigit(chars[3]) else { return nil }
            let value = Int16(bitPattern: UInt16(bigEndian(bytes, 2)))
            return Double(value) / Double(1 << frac)
        case (UInt8(ascii: "f"), UInt8(ascii: "p")):
            guard size == 2, let frac = hexDigit(chars[3]) else { return nil }
            return Double(bigEndian(bytes, 2)) / Double(1 << frac)
        default:
            return nil
        }
    }

    private static func bigEndian(_ bytes: [UInt8], _ count: Int) -> UInt32 {
        bytes.prefix(count).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private static func littleEndian(_ bytes: [UInt8], _ count: Int) -> UInt32 {
        (0..<count).reduce(UInt32(0)) { $0 | (UInt32(bytes[$1]) << UInt32(8 * $1)) }
    }

    private static func hexDigit(_ char: UInt8) -> Int? {
        switch char {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): return Int(char - UInt8(ascii: "0"))
        case UInt8(ascii: "a")...UInt8(ascii: "f"): return Int(char - UInt8(ascii: "a")) + 10
        default: return nil
        }
    }
}
