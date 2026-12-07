import Foundation
import Testing

@testable import SystemKit

extension Tag {
    @Tag static var hardware: Self
}

/// CI VMs have no SMC; set `GAUGE_SKIP_HARDWARE` to skip tests tagged `.hardware`.
let skipHardware = ProcessInfo.processInfo.environment["GAUGE_SKIP_HARDWARE"] != nil

private func key(_ s: String) -> SMCKey {
    guard let k = SMCKey(s) else { fatalError("bad key \(s)") }
    return k
}

@Suite struct SMCKeyTests {
    @Test func roundTrip() {
        #expect(SMCKey(rawValue: 0x5443_3050).description == "TC0P")
        #expect(SMCKey("TC0P")?.rawValue == 0x5443_3050)
    }
    @Test func hashKey() { #expect(SMCKey("#KEY")?.rawValue == 0x234b_4559) }
    @Test func rejectsWrongLength() {
        #expect(SMCKey("abc") == nil)
        #expect(SMCKey("TOO_LONG") == nil)
    }
    @Test func nonASCIIKeyDescriptionHasFourCharacters() {
        #expect(SMCKey(rawValue: 0x7569_ffff).description.count == 4)
        #expect(SMCKey(rawValue: 0x7569_ffff).description == "ui\u{FF}\u{FF}")
    }
    @Test func decodesTypeCodeWithNonASCIITail() {
        let type = SMCKey(rawValue: 0x7569_ffff)
        #expect(SMCValueDecoder.decode(type: type, bytes: [7], size: 1) == 7)
    }
    @Test func rejectsNonASCII() { #expect(SMCKey("TC0é") == nil) }
}

@Suite struct SMCValueDecoderTests {
    private func decode(_ t: String, _ b: [UInt8], size: Int? = nil) -> Double? {
        SMCValueDecoder.decode(type: key(t), bytes: b, size: size ?? b.count)
    }

    @Test func float32() {
        let bytes = withUnsafeBytes(of: Float(42.5).bitPattern.littleEndian) { Array($0) }
        #expect(decode("flt ", bytes) == 42.5)
        #expect(decode("flt ", Array(bytes[0..<2])) == nil)
    }
    @Test func sp78() {
        #expect(decode("sp78", [0x2d, 0x80]) == 45.5)
        #expect(decode("sp78", [0xff, 0x00]) == -1.0)
    }
    @Test func fpe2() { #expect(decode("fpe2", [0x1f, 0x40]) == 2000) }
    @Test func unsigned() {
        #expect(decode("ui16", [0x01, 0x02]) == 258)
        #expect(decode("ui32", [0, 0, 0x05, 0]) == 1280)
    }
    @Test func signed() {
        #expect(decode("si8 ", [0xfe]) == -2)
        #expect(decode("si16", [0xff, 0x9c]) == -100)
    }
    @Test func flag() { #expect(decode("flag", [1]) == 1) }
    @Test func ioft() { #expect(decode("ioft", [0x00, 0x80, 0x03, 0, 0, 0, 0, 0]) == 3.5) }
    @Test func stringTypeIsNil() { #expect(decode("ch8*", [0x61, 0x62]) == nil) }
    @Test func unknownTypeIsNil() {
        #expect(SMCValueDecoder.decode(type: key("zzzz"), bytes: [1, 2], size: 2) == nil)
    }
    @Test func shortBufferIsNil() {
        #expect(SMCValueDecoder.decode(type: key("flt "), bytes: [0, 0], size: 4) == nil)
    }
}
