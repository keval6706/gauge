import Testing

@testable import GaugeCore

@Suite struct FeatureIDTests {
    @Test func literalAndRawValue() {
        let id: FeatureID = "cpu"
        #expect(id.rawValue == "cpu")
        #expect(FeatureID(rawValue: "cpu") == id)
    }
}
