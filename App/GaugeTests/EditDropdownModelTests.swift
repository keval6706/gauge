import AppKit
import Foundation
import GaugeCore
import GaugeUI
import SwiftUI
import Testing

@testable import Gauge

/// Finds the apps it is told about, at /Applications/<name>.app.
@MainActor private final class FakeApps: ApplicationResolving {
    let installed: [String: String]

    init(_ installed: [String: String]) {
        self.installed = installed
    }

    func application(bundleID: String) -> ResolvedApplication? {
        installed[bundleID].map {
            ResolvedApplication(id: bundleID, name: $0, url: URL(filePath: "/Applications/\($0).app"), icon: NSImage())
        }
    }

    func bundleID(ofAppAt url: URL) -> String? {
        installed.first { "/Applications/\($0.value).app" == url.path(percentEncoded: false) }?.key
    }

    func open(_ app: ResolvedApplication) {}
}

/// Pins Edit Dropdown's draft: nothing is saved until Save, Cancel drops the edits, and
/// Reset goes back to the defaults in the sheet only.
@MainActor
@Suite(.serialized)
final class EditDropdownModelTests {
    private let defaults: UserDefaults
    private let customization: DropdownCustomization
    private let apps = FakeApps(["com.apple.ActivityMonitor": "Activity Monitor", "com.example.Mail": "Mail"])
    private static let user = DropdownColorWell(id: "user", title: "User", defaultColor: .blue)

    init() {
        defaults = UserDefaults(suiteName: Self.suiteName) ?? .standard
        defaults.removePersistentDomain(forName: Self.suiteName)
        customization = DropdownCustomization(
            featureID: "cpu",
            sections: [
                DropdownSection(id: "graph", title: "Graph"), DropdownSection(id: "cores", title: "Cores"),
                DropdownSection.apps,
            ],
            colorWells: [Self.user, .sectionTitles], defaultApps: ["com.apple.ActivityMonitor"],
            settings: SettingsStore(defaults: defaults))
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.EditDropdownModelTests"

    private func makeModel() -> EditDropdownModel {
        EditDropdownModel(customization: customization, applications: apps)
    }

    @Test func editsApplyOnlyOnSave() {
        let model = makeModel()
        model.setShown(false, sectionID: "cores")
        model.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        model.setColor(RGBAColor(red: 1, green: 0, blue: 0), wellID: "user")
        #expect(customization.visibleSectionIDs == ["graph", "cores", "apps"])
        model.save()
        #expect(customization.visibleSectionIDs == ["apps", "graph"])
        #expect(customization.palette.overrides["user"] == RGBAColor(red: 1, green: 0, blue: 0))
    }

    @Test func cancelKeepsWhatWasSaved() {
        let model = makeModel()
        model.setShown(false, sectionID: "graph")
        model.removeApp("com.apple.ActivityMonitor")
        #expect(model.hasChanges)
        // Cancel simply drops the model; a new sheet starts from the saved choices.
        let reopened = makeModel()
        #expect(!reopened.hasChanges)
        #expect(reopened.draft == customization.savedEdit)
        #expect(customization.apps == ["com.apple.ActivityMonitor"])
    }

    @Test func resetGoesBackToTheDefaultsInTheSheetOnly() {
        customization.save(
            DropdownEdit(
                sections: [
                    DropdownSectionState(id: "cores", isShown: false), DropdownSectionState(id: "graph", isShown: true),
                    DropdownSectionState(id: "apps", isShown: true),
                ], colors: ["user": RGBAColor(red: 0, green: 1, blue: 0)], apps: []))
        let model = makeModel()
        model.reset()
        #expect(model.draft == customization.defaultEdit)
        #expect(customization.visibleSectionIDs == ["graph", "apps"])
        model.save()
        #expect(customization.savedEdit == customization.defaultEdit)
    }

    @Test func moveUpAndDownStopAtTheEnds() {
        let model = makeModel()
        model.moveSection("graph", by: -1)
        #expect(model.draft.sections.map(\.id) == ["graph", "cores", "apps"])
        model.moveSection("graph", by: 1)
        #expect(model.draft.sections.map(\.id) == ["cores", "graph", "apps"])
        model.moveSection("apps", by: 1)
        #expect(model.draft.sections.map(\.id) == ["cores", "graph", "apps"])
    }

    /// Dragging a section drops it at a place in the list, clamped to the ends.
    @Test func draggingMovesASectionToAPlace() {
        let model = makeModel()
        model.moveSection("graph", to: 2)
        #expect(model.draft.sections.map(\.id) == ["cores", "apps", "graph"])
        model.moveSection("graph", to: 0)
        #expect(model.draft.sections.map(\.id) == ["graph", "cores", "apps"])
        model.moveSection("apps", to: 9)
        #expect(model.draft.sections.map(\.id) == ["graph", "cores", "apps"])
    }

    @Test func appsAreAddedFromTheirBundleOnceAndRemoved() {
        let model = makeModel()
        #expect(model.addApp(at: URL(filePath: "/Applications/Mail.app")))
        #expect(!model.addApp(at: URL(filePath: "/Applications/Mail.app")))
        #expect(!model.addApp(at: URL(filePath: "/Applications/Unknown.app")))
        #expect(!model.addApp(at: URL(filePath: "/Users/someone/Mail.app")))
        #expect(EditDropdownModel.isApplicationBundle(URL(filePath: "/System/Applications/Utilities/Terminal.app")))
        #expect(!EditDropdownModel.isApplicationBundle(URL(filePath: "/Applications/../tmp/X.app")))
        #expect(model.draft.apps == ["com.apple.ActivityMonitor", "com.example.Mail"])
        #expect(model.resolvedApps.map(\.name) == ["Activity Monitor", "Mail"])
        model.removeApp("com.apple.ActivityMonitor")
        #expect(model.draft.apps == ["com.example.Mail"])
    }

    @Test func clearingAColourGoesBackToTheDefault() {
        let model = makeModel()
        model.setColor(RGBAColor(red: 1, green: 0, blue: 0), wellID: "user")
        model.setColor(nil, wellID: "user")
        #expect(model.draft.colors.isEmpty)
    }
}
