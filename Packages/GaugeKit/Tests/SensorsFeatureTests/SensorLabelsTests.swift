import Testing

@testable import SensorsFeature

/// A small table: one model entry plus generic rules covering each matching feature.
let testTable = SensorLabelTable(
    version: 1,
    generic: [
        SensorLabelRule(
            source: .hid, match: .prefix, pattern: "PMU tdie", label: "CPU Die {n}", category: "cpu",
            numberOffset: nil),
        SensorLabelRule(
            source: .hid, match: .exact, pattern: "PMU tcal", label: "", category: "ignore", numberOffset: nil),
        SensorLabelRule(
            source: .hid, match: .prefix, pattern: "NAND CH", label: "SSD {n}", category: "storage", numberOffset: 1),
        SensorLabelRule(
            source: .hid, match: .exact, pattern: "gas gauge battery", label: "Battery {n}", category: "battery",
            numberOffset: nil),
        SensorLabelRule(
            source: .smc, match: .prefix, pattern: "TB", label: "Battery {n}", category: "battery", numberOffset: 1),
        SensorLabelRule(
            source: .smc, match: .prefix, pattern: "Tp", label: "SoC Sensor {n}", category: "soc", numberOffset: nil),
    ],
    models: ["Mac16,5": mac165Rules])

/// Model rules for the test table: a battery key and a prefix that the generic rules label differently.
private let mac165Rules = [
    SensorLabelRule(
        source: .smc, match: .exact, pattern: "TB0T", label: "Main Battery", category: "battery",
        numberOffset: nil),
    SensorLabelRule(
        source: .smc, match: .prefix, pattern: "Tp", label: "Performance Core {n}", category: "cpu",
        numberOffset: nil),
]

@Suite struct SensorLabelsTests {
    @Test func bundledTableDecodesWithKnownCategories() {
        let labeller = SensorLabeller.bundled(model: "Mac16,5")
        let label = labeller.label(source: .hid, rawName: "PMU tdie3")
        #expect(label?.name == "CPU Die 3")
        #expect(label?.category == .cpu)
        let battery = labeller.label(source: .smc, rawName: "TB2T")
        #expect(battery?.name == "Battery 3")
        #expect(battery?.category == .battery)
    }

    @Test func numberUsesDigitsAfterPrefixPlusOffset() {
        let labeller = SensorLabeller(table: testTable, model: nil)
        #expect(labeller.label(source: .hid, rawName: "NAND CH0 temp")?.name == "SSD 1")
        #expect(labeller.label(source: .hid, rawName: "PMU tdie10")?.name == "CPU Die 10")
    }

    @Test func labelWithoutDigitsDropsTheNumberAndItsSpace() {
        let labeller = SensorLabeller(table: testTable, model: nil)
        #expect(labeller.label(source: .hid, rawName: "gas gauge battery")?.name == "Battery")
    }

    @Test func modelRulesWinOverGenericRules() {
        let labeller = SensorLabeller(table: testTable, model: "Mac16,5")
        #expect(labeller.label(source: .smc, rawName: "TB0T")?.name == "Main Battery")
        #expect(labeller.label(source: .smc, rawName: "Tp05")?.name == "Performance Core 5")
        #expect(labeller.label(source: .smc, rawName: "Tp05")?.category == .cpu)
        // No model rule matches, so the generic rule applies.
        #expect(labeller.label(source: .smc, rawName: "TB1T")?.name == "Battery 2")
        let generic = SensorLabeller(table: testTable, model: nil)
        #expect(generic.label(source: .smc, rawName: "Tp05")?.category == .soc)
    }

    @Test func ignoredSensorsReturnNil() {
        let labeller = SensorLabeller(table: testTable, model: nil)
        #expect(labeller.label(source: .hid, rawName: "PMU tcal") == nil)
    }

    @Test func unknownModelListsUnmatchedSMCKeysAsOther() {
        let labeller = SensorLabeller(table: testTable, model: "Mac99,1")
        let label = labeller.label(source: .smc, rawName: "TCMz")
        #expect(label?.name == "TCMz")
        #expect(label?.category == .other)
    }

    @Test func knownModelIgnoresUnlistedSMCKeys() {
        let labeller = SensorLabeller(table: testTable, model: "Mac16,5")
        #expect(labeller.label(source: .smc, rawName: "TCMz") == nil)
    }

    @Test func unmatchedHIDNameKeepsItsNameAsOther() {
        let labeller = SensorLabeller(table: testTable, model: "Mac16,5")
        let label = labeller.label(source: .hid, rawName: "als-temp")
        #expect(label?.name == "als-temp")
        #expect(label?.category == .other)
    }

    @Test func unknownCategoryInTheTableFallsBackToOther() {
        let rule = SensorLabelRule(
            source: .hid, match: .exact, pattern: "x", label: "X", category: "bogus", numberOffset: nil)
        let table = SensorLabelTable(version: 1, generic: [rule], models: [:])
        #expect(SensorLabeller(table: table, model: nil).label(source: .hid, rawName: "x")?.category == .other)
    }

    @Test func categoriesAreOrderedForDisplay() {
        #expect(SensorCategory.allCases.sorted() == [.cpu, .gpu, .soc, .memory, .storage, .battery, .other])
        #expect(SensorCategory.groupedCases == [.cpu, .gpu, .soc, .memory, .storage, .battery])
        #expect(SensorCategory.hottestCategories == [.cpu, .gpu, .soc])
        #expect(String(localized: SensorCategory.soc.displayName) == "SoC")
    }
}
