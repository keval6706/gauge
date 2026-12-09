import Testing

@testable import GaugeCore

@Suite struct MenuBarInstanceIDTests {
    @Test(arguments: [
        ("cpu", "cpu"), ("cpu#2", "cpu"), ("battery.device.a#3", "battery.device.a"), ("spacer#4", "spacer"),
    ])
    func templateIDIsThePartBeforeTheHash(instanceID: String, templateID: String) {
        #expect(MenuBarInstanceID.templateID(of: instanceID) == templateID)
    }

    @Test func spacersAreRecognised() {
        #expect(MenuBarInstanceID.isSpacer("spacer"))
        #expect(MenuBarInstanceID.isSpacer("spacer#2"))
        #expect(!MenuBarInstanceID.isSpacer("cpu"))
        #expect(!MenuBarInstanceID.isSpacer("spacers"))
    }

    /// The first instance keeps the template's own id, so its existing settings still apply.
    @Test func firstInstanceKeepsTheTemplateID() {
        #expect(MenuBarInstanceID.next(for: "cpu", taken: []) == "cpu")
    }

    @Test func furtherInstancesAreNumberedFromTwo() {
        #expect(MenuBarInstanceID.next(for: "cpu", taken: ["cpu"]) == "cpu#2")
        #expect(MenuBarInstanceID.next(for: "cpu", taken: ["cpu", "cpu#2"]) == "cpu#3")
    }

    @Test func freedIDsAreReused() {
        #expect(MenuBarInstanceID.next(for: "cpu", taken: ["cpu#2"]) == "cpu")
        #expect(MenuBarInstanceID.next(for: "cpu", taken: ["cpu", "cpu#3"]) == "cpu#2")
    }
}
