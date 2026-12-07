import GaugeFeatures
import GaugeUI
import Testing

@Suite @MainActor struct FeatureRegistryTests {
    @Test func registersTheCPUFeature() {
        #expect(FeatureRegistry.makeAll().map(\.featureID).contains("cpu"))
    }

    @Test func registryOrderIsCPUMemorySensorsNetworkDiskBattery() {
        #expect(
            FeatureRegistry.makeAll().map(\.featureID.rawValue) == [
                "cpu", "memory", "sensors", "network", "disk", "battery",
            ])
    }

    @Test func featureIDsAreUnique() {
        let ids = FeatureRegistry.makeAll().map(\.featureID)
        #expect(Set(ids).count == ids.count)
    }

    /// Item ids become settings keys and autosave names, so they must be unique app-wide.
    @Test func menuBarItemIDsAreUniqueAcrossAllFeatures() {
        let ids = FeatureRegistry.makeAll().flatMap(\.menuBarItems).map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    /// Every feature, available on this Mac or not, lists its items so Settings can show them.
    @Test func everyFeatureHasItemsWithStyles() {
        for feature in FeatureRegistry.makeAll() {
            #expect(!feature.menuBarItems.isEmpty, "\(feature.featureID) has no menu bar items")
            for item in feature.menuBarItems {
                #expect(!item.supportedStyles.isEmpty, "\(item.id) has no styles")
            }
        }
    }
}
