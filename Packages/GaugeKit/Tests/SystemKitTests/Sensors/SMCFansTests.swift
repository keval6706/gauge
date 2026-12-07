import Testing

@testable import SystemKit

@Suite struct SMCFansTests {
    @Test func fanKeysFollowTheSMCNaming() {
        let keys = SMCFans.keys(forFan: 1)
        #expect(keys.actual.description == "F1Ac")
        #expect(keys.minimum.description == "F1Mn")
        #expect(keys.maximum.description == "F1Mx")
    }

    @Test func missingFanCountKeyMeansNoFans() {
        #expect(SMCFans.fanCount(fromFNum: nil) == 0)
        #expect(SMCFans.fanCount(fromFNum: 2) == 2)
        #expect(SMCFans.fanCount(fromFNum: 42) == SMCFans.maximumFanCount)
        #expect(SMCFans.fanCount(fromFNum: -1) == 0)
    }

    @Test(.tags(.hardware), .enabled(if: !skipHardware)) func fansArePlausible() throws {
        let smc = try SMCConnection()
        let fans = try SMCFans.read(using: smc)
        #expect(fans.count == SMCFans.count(using: smc))
        #expect(fans.allSatisfy { $0.minimumRPM <= $0.maximumRPM && $0.rpm >= 0 })
    }
}
