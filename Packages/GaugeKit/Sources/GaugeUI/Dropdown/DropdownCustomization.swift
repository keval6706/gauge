import GaugeCore
import Observation
import SwiftUI

/// A part of a feature's dropdown the user can show, hide and move in Edit Dropdown.
public struct DropdownSection: Identifiable, Sendable {
    /// Stable id, saved in settings; never changes once shipped.
    public let id: String
    /// The section's name in Edit Dropdown.
    public let title: LocalizedStringResource
    /// Whether the section is shown until the user hides it.
    public let isShownByDefault: Bool
    /// The key of an older option that already stored whether the section is shown; see
    /// ``DropdownSectionDefault/visibilityKey``.
    public let visibilityKey: String?

    /// Creates a section.
    public init(
        id: String, title: LocalizedStringResource, isShownByDefault: Bool = true, visibilityKey: String? = nil
    ) {
        self.id = id
        self.title = title
        self.isShownByDefault = isShownByDefault
        self.visibilityKey = visibilityKey
    }

    /// The apps row, the last section of every dropdown that has one.
    public static let apps = DropdownSection(
        id: appsID, title: LocalizedStringResource("Apps", bundle: .gaugeUI))

    /// The apps row's id.
    public static let appsID = "apps"

    /// The section as the layout logic sees it.
    public var layoutDefault: DropdownSectionDefault {
        DropdownSectionDefault(id: id, isShownByDefault: isShownByDefault, visibilityKey: visibilityKey)
    }
}

/// A colour of a feature's dropdown the user can change in Edit Dropdown.
public struct DropdownColorWell: Identifiable, Sendable {
    /// Stable id, saved in settings; never changes once shipped.
    public let id: String
    /// The colour's name in Edit Dropdown, for example "User".
    public let title: LocalizedStringResource
    /// The colour used until the user picks another, from ``GaugeColor``.
    public let defaultColor: Color

    /// Creates a colour well.
    public init(id: String, title: LocalizedStringResource, defaultColor: Color) {
        self.id = id
        self.title = title
        self.defaultColor = defaultColor
    }

    /// The tiles' titles, drawn in the secondary label colour by default.
    public static let sectionTitles = DropdownColorWell(
        id: sectionTitlesID, title: LocalizedStringResource("Section titles", bundle: .gaugeUI),
        defaultColor: .secondary)

    /// The section titles' id.
    public static let sectionTitlesID = "sectionTitles"
}

/// Everything Edit Dropdown changes for one feature, saved together.
public struct DropdownEdit: Equatable, Sendable {
    /// Every section in order, with whether it is shown.
    public var sections: [DropdownSectionState]
    /// The colours the user picked, by well id; a well missing here uses its default.
    public var colors: [String: RGBAColor]
    /// The apps row's bundle identifiers, in order.
    public var apps: [String]

    /// Creates an edit.
    public init(sections: [DropdownSectionState], colors: [String: RGBAColor], apps: [String]) {
        self.sections = sections
        self.colors = colors
        self.apps = apps
    }
}

/// The colours a dropdown draws with: the user's choice or the well's default.
public struct DropdownPalette: Sendable {
    /// The user's colours, by well id.
    public let overrides: [String: RGBAColor]

    /// Creates a palette with `overrides`.
    public init(overrides: [String: RGBAColor] = [:]) {
        self.overrides = overrides
    }

    /// The colour for `well`: the user's, else its default.
    public func color(_ well: DropdownColorWell) -> Color {
        overrides[well.id]?.color ?? well.defaultColor
    }

    /// The colour for the well with `id` when the user picked one; nil for the default.
    public func override(_ id: String) -> Color? { overrides[id]?.color }
}

extension EnvironmentValues {
    /// The colours of the dropdown being drawn; ``DropdownContainer`` and the tiles read it.
    @Entry public var dropdownPalette = DropdownPalette()
}

/// One feature's dropdown layout, colours and apps row, read from ``SettingsStore`` and kept
/// current: the feature's dropdown observes it, and Edit Dropdown saves through it, so an open
/// dropdown follows a save at once.
@MainActor
@Observable
public final class DropdownCustomization {
    /// The feature this belongs to.
    public let featureID: FeatureID
    /// The sections in their default order.
    public let sections: [DropdownSection]
    /// The colours the user can change.
    public let colorWells: [DropdownColorWell]
    /// The apps row until the user saves one.
    public let defaultApps: [String]

    /// The sections in order, with whether each is shown.
    public private(set) var sectionStates: [DropdownSectionState]
    /// The colours in use.
    public private(set) var palette: DropdownPalette
    /// The apps row's bundle identifiers, in order.
    public private(set) var apps: [String]

    @ObservationIgnored private let settings: SettingsStore

    /// Reads the feature's choices from `settings`.
    public init(
        featureID: FeatureID, sections: [DropdownSection], colorWells: [DropdownColorWell],
        defaultApps: [String] = [], settings: SettingsStore = SettingsStore()
    ) {
        self.featureID = featureID
        self.sections = sections
        self.colorWells = colorWells
        self.defaultApps = defaultApps
        self.settings = settings
        self.sectionStates = []
        self.palette = DropdownPalette()
        self.apps = []
        reload()
    }

    private var layoutDefaults: [DropdownSectionDefault] { sections.map(\.layoutDefault) }

    /// Reads everything again from the store.
    public func reload() {
        let edit = savedEdit
        if sectionStates != edit.sections { sectionStates = edit.sections }
        if palette.overrides != edit.colors { palette = DropdownPalette(overrides: edit.colors) }
        if apps != edit.apps { apps = edit.apps }
    }

    /// The ids of the shown sections, in order.
    public var visibleSectionIDs: [String] { DropdownLayout.visibleIDs(sectionStates) }

    /// Whether the section `id` is shown.
    public func isShown(_ id: String) -> Bool {
        sectionStates.first { $0.id == id }?.isShown ?? false
    }

    /// Shows or hides one section now, as an Options toggle does.
    public func setShown(_ isShown: Bool, sectionID: String) {
        settings.setDropdownSectionShown(isShown, sectionID: sectionID, featureID: featureID, sections: layoutDefaults)
        reload()
    }

    /// A binding to whether the section `id` is shown, saving at once.
    public func shownBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { self.isShown(id) }, set: { self.setShown($0, sectionID: id) })
    }

    /// The choices as saved.
    public var savedEdit: DropdownEdit {
        let colors = colorWells.reduce(into: [String: RGBAColor]()) { result, well in
            result[well.id] = settings.dropdownColor(featureID: featureID, wellID: well.id)
        }
        return DropdownEdit(
            sections: settings.dropdownSections(featureID: featureID, sections: layoutDefaults), colors: colors,
            apps: settings.dropdownApps(featureID: featureID) ?? defaultApps)
    }

    /// The choices a new user has.
    public var defaultEdit: DropdownEdit {
        DropdownEdit(
            sections: DropdownLayout.merge(order: nil, hidden: [], sections: layoutDefaults), colors: [:],
            apps: defaultApps)
    }

    /// Saves `edit` and applies it to the dropdown.
    public func save(_ edit: DropdownEdit) {
        settings.setDropdownSections(edit.sections, featureID: featureID, sections: layoutDefaults)
        for well in colorWells {
            settings.setDropdownColor(edit.colors[well.id], featureID: featureID, wellID: well.id)
        }
        settings.setDropdownApps(edit.apps, featureID: featureID)
        reload()
    }

    /// The colour for `well`.
    public func color(_ well: DropdownColorWell) -> Color { palette.color(well) }
}
