import Testing

@testable import SystemKit

@Suite struct HardwareModelTests {
    // sysctl works on VMs too, so this is not tagged `.hardware`.
    @Test func hardwareModelLooksLikeAMacIdentifier() {
        #expect(HardwareModel.identifier()?.contains(",") == true)
    }
}
