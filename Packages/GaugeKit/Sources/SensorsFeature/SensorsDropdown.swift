import GaugeCore
import GaugeUI
import SwiftUI

/// What Edit Dropdown can change in the Temperature and Fans dropdowns: their sections, in
/// today's order (each dropdown shows its own), and the temperature graph's colour.
enum SensorsDropdown {
    /// The sections, top to bottom by default: the Temperature dropdown's, then the Fans
    /// dropdown's, then the apps row both show.
    static let sections = [
        DropdownSection(id: "graph", title: resource("Temperature Graph")),
        DropdownSection(id: "temperatures", title: resource("Temperatures")),
        DropdownSection(id: "fansGraph", title: resource("Fans Graph")),
        DropdownSection(id: "fans", title: resource("Fans")),
        DropdownSection.apps,
    ]

    /// The hottest temperature in the graph.
    static let temperature = DropdownColorWell(
        id: "temperature", title: resource("Temperature"), defaultColor: GaugeColor.temperature)

    /// Every colour Edit Dropdown offers.
    static let colorWells = [temperature, .sectionTitles]

    /// The Sensors dropdowns' customization, read from `settings`, with an empty apps row.
    @MainActor static func customization(settings: SettingsStore = SettingsStore()) -> DropdownCustomization {
        DropdownCustomization(
            featureID: SensorsMonitor.id, sections: sections, colorWells: colorWells, defaultApps: [],
            settings: settings)
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .sensorsFeature)
    }
}
