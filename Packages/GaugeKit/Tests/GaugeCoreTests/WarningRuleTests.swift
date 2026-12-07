import Testing

@testable import GaugeCore

@Suite struct WarningRuleTests {
    @Test func aboveRuleIsInclusiveAndIgnoresMissingValues() {
        let rule = WarningRule(
            comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9,
            defaultEnabled: false)
        #expect(rule.isTriggered(value: 0.9, threshold: 0.9, enabled: true))
        #expect(!rule.isTriggered(value: 0.89, threshold: 0.9, enabled: true))
        #expect(!rule.isTriggered(value: 0.99, threshold: 0.9, enabled: false))
        #expect(!rule.isTriggered(value: nil, threshold: 0.9, enabled: true))
    }

    @Test func belowRuleIsInclusive() {
        let rule = WarningRule(
            comparison: .below, range: 0.05...0.5, step: 0.05, defaultThreshold: 0.2,
            defaultEnabled: true)
        #expect(rule.isTriggered(value: 0.2, threshold: 0.2, enabled: true))
        #expect(!rule.isTriggered(value: 0.21, threshold: 0.2, enabled: true))
    }

    @Test func thresholdIsClampedIntoRange() {
        let rule = WarningRule(
            comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9,
            defaultEnabled: false)
        #expect(rule.isTriggered(value: 0.5, threshold: 0.1, enabled: true))
        #expect(!rule.isTriggered(value: 0.99, threshold: 5, enabled: true))
    }

    @Test func onOffRuleTriggersAtOneOnly() {
        let rule = WarningRule.onOff(defaultEnabled: true)
        #expect(rule.isTriggered(value: 1, threshold: 1, enabled: true))
        #expect(!rule.isTriggered(value: 0, threshold: 1, enabled: true))
        #expect(!rule.isTriggered(value: nil, threshold: 1, enabled: true))
        #expect(rule.defaultEnabled)
        #expect(!WarningRule.onOff(defaultEnabled: false).defaultEnabled)
        #expect(!rule.hasAdjustableThreshold)
    }

    @Test func sliderRuleHasAdjustableThreshold() {
        let rule = WarningRule(
            comparison: .above, range: 0.5...1, step: 0.05, defaultThreshold: 0.9,
            defaultEnabled: false)
        #expect(rule.hasAdjustableThreshold)
    }
}
