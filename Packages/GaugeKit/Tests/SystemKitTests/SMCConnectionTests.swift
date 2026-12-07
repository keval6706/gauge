import Testing

@testable import SystemKit

@Suite struct SMCParamLayoutTests {
    @Test func matchesCStructSize() { #expect(MemoryLayout<SMCParam>.size == 80) }
    @Test func fieldOffsetsMatchCStruct() {
        #expect(MemoryLayout<SMCParam>.offset(of: \.keyInfoDataSize) == 28)
        #expect(MemoryLayout<SMCParam>.offset(of: \.result) == 40)
        #expect(MemoryLayout<SMCParam>.offset(of: \.data8) == 42)
        #expect(MemoryLayout<SMCParam>.offset(of: \.data32) == 44)
        #expect(MemoryLayout<SMCParam>.offset(of: \.bytes) == 48)
    }
}

@Suite struct SMCValueTests {
    @Test func numberDecodesBytes() throws {
        let value = SMCValue(
            key: try #require(SMCKey("#KEY")), type: try #require(SMCKey("ui32")),
            bytes: [0, 0, 0x0d, 0xba])
        #expect(value.number == 3514)
    }
}

@Suite struct SMCConnectionTests {
    @Test func missingServiceThrows() {
        #expect(throws: SystemKitError.serviceNotFound("NoSuchService")) {
            try SMCConnection(serviceName: "NoSuchService")
        }
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func readsKeyCount() throws {
        #expect(try SMCConnection().keyCount() > 100)
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func keyCountMatchesHashKEY() throws {
        let smc = try SMCConnection()
        #expect(try smc.read(try #require(SMCKey("#KEY"))).number == Double(try smc.keyCount()))
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func keyAtIndexRoundTripsThroughRead() throws {
        let smc = try SMCConnection()
        let first = try smc.key(at: 0)
        #expect(try smc.read(first).key == first)
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func unknownKeyThrowsKeyNotFound() throws {
        let smc = try SMCConnection()
        #expect(throws: SystemKitError.keyNotFound("zzzz")) {
            try smc.read(try #require(SMCKey("zzzz")))
        }
    }
}
