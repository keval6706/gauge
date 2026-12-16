import Testing

@testable import SystemKit

struct DisplaySpeakersTests {
    @Test func theChecksumXorsEveryByteWithTheAddresses() {
        #expect(
            DisplaySpeakers.checksum([0x84, 0x03, 0x62, 0x00, 0x32], seed: 0x6E ^ 0x51) == 0x6E ^ 0x51 ^ 0x84 ^ 0x03
                ^ 0x62 ^ 0x32)
    }

    @Test func aVolumeReplyIsRead() {
        let reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x62, 0x00, 0x00, 0x64, 0x00, 0x19, 0x00, 0x00]
        #expect(DisplaySpeakers.parseVolume(reply) == 0.25)
        #expect(DisplaySpeakers.parseVolume([0x6E, 0x88, 0x02, 0x01, 0x62, 0, 0, 0x64, 0, 0x19]) == nil)
        #expect(DisplaySpeakers.parseVolume([0x6E]) == nil)
    }
}
