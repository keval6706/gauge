import Foundation
import GaugeCore
import GaugeUI
import Observation

/// The Edit Dropdown sheet's draft for one feature: section order and visibility, colours
/// and the apps row. Nothing is saved until ``save()``; Cancel just drops the model, and
/// ``reset()`` goes back to the defaults in the draft only.
@MainActor
@Observable
final class EditDropdownModel: Identifiable {
    /// The choices as edited so far.
    private(set) var draft: DropdownEdit
    /// The apps row's selected app, which − removes.
    var selectedAppID: String?

    @ObservationIgnored let customization: DropdownCustomization
    @ObservationIgnored let applications: any ApplicationResolving
    @ObservationIgnored private let saved: DropdownEdit

    /// Starts from the saved choices of `customization`.
    init(customization: DropdownCustomization, applications: any ApplicationResolving = WorkspaceApplications()) {
        self.customization = customization
        self.applications = applications
        self.saved = customization.savedEdit
        self.draft = saved
    }

    /// Whether the draft differs from what is saved.
    var hasChanges: Bool { draft != saved }

    /// The section described by `id`.
    func section(_ id: String) -> DropdownSection? {
        customization.sections.first { $0.id == id }
    }

    /// Shows or hides a section.
    func setShown(_ isShown: Bool, sectionID: String) {
        draft.sections = draft.sections.map {
            $0.id == sectionID ? DropdownSectionState(id: $0.id, isShown: isShown) : $0
        }
    }

    /// Moves sections as a `List`'s `onMove` reports.
    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        var sections = draft.sections
        sections.move(fromOffsets: source, toOffset: destination)
        draft.sections = sections
    }

    /// Moves a section to `index` in the list, clamped to the ends, as a drag drops it.
    func moveSection(_ id: String, to index: Int) {
        let order = MenuBarOrder.moving(id, to: index, in: draft.sections.map(\.id))
        draft.sections = MenuBarOrder.arrange(draft.sections, id: \.id, savedOrder: order)
    }

    /// Moves one section up (`offset` -1) or down (+1), for VoiceOver; nothing at either end.
    func moveSection(_ id: String, by offset: Int) {
        guard let index = draft.sections.firstIndex(where: { $0.id == id }) else { return }
        let target = index + offset
        guard draft.sections.indices.contains(target) else { return }
        var sections = draft.sections
        sections.swapAt(index, target)
        draft.sections = sections
    }

    /// The colour shown for `well`: the draft's, else the default.
    func color(_ well: DropdownColorWell) -> RGBAColor? {
        draft.colors[well.id]
    }

    /// Picks `color` for `wellID`; nil goes back to the default.
    func setColor(_ color: RGBAColor?, wellID: String) {
        var colors = draft.colors
        colors[wellID] = color
        draft.colors = colors
    }

    /// The apps row's apps that are installed, in order.
    var resolvedApps: [ResolvedApplication] { applications.applications(draft.apps) }

    /// The folders apps can be added from: /Applications and macOS's own apps, which
    /// Finder shows in it.
    static let applicationFolders = ["/Applications/", "/System/Applications/"]

    /// Whether `url` is an app bundle inside ``applicationFolders``.
    static func isApplicationBundle(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        return url.pathExtension == "app" && applicationFolders.contains { path.hasPrefix($0) }
    }

    /// Adds the app bundle at `url` to the apps row. Returns false when it isn't an app in
    /// ``applicationFolders`` or is already in the row.
    @discardableResult
    func addApp(at url: URL) -> Bool {
        guard Self.isApplicationBundle(url), let id = applications.bundleID(ofAppAt: url), !draft.apps.contains(id)
        else { return false }
        draft.apps += [id]
        selectedAppID = id
        return true
    }

    /// Removes `bundleID` from the apps row.
    func removeApp(_ bundleID: String) {
        draft.apps = draft.apps.filter { $0 != bundleID }
        if selectedAppID == bundleID { selectedAppID = nil }
    }

    /// Puts the defaults in the draft; they are saved only with ``save()``.
    func reset() {
        draft = customization.defaultEdit
        selectedAppID = nil
    }

    /// Saves the draft, which applies it to open dropdowns.
    func save() {
        customization.save(draft)
    }
}
