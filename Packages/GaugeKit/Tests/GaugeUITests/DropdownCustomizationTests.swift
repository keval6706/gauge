import AppKit
import GaugeCore
import SwiftUI
import Testing

@testable import GaugeUI

/// Finds a fixed set of apps and records which were opened.
@MainActor final class FakeApplications: ApplicationResolving {
    var installed: [String: String]
    private(set) var opened: [String] = []

    init(installed: [String: String]) {
        self.installed = installed
    }

    func application(bundleID: String) -> ResolvedApplication? {
        installed[bundleID].map {
            ResolvedApplication(
                id: bundleID, name: $0, url: URL(filePath: "/Applications/\($0).app"), icon: NSImage())
        }
    }

    func bundleID(ofAppAt url: URL) -> String? {
        installed.first { "/Applications/\($0.value).app" == url.path(percentEncoded: false) }?.key
    }

    func open(_ app: ResolvedApplication) { opened.append(app.id) }
}

@Suite @MainActor struct DropdownCustomizationTests {
    private static let user = DropdownColorWell(id: "user", title: "User", defaultColor: .blue)
    private static let sections = [
        DropdownSection(id: "graph", title: "Graph"), DropdownSection(id: "cores", title: "Cores"),
        DropdownSection.apps,
    ]

    private func make(_ defaults: UserDefaults, apps: [String] = ["com.apple.ActivityMonitor"])
        -> DropdownCustomization
    {
        DropdownCustomization(
            featureID: "cpu", sections: Self.sections, colorWells: [Self.user, .sectionTitles], defaultApps: apps,
            settings: SettingsStore(defaults: defaults))
    }

    @Test func defaultsShowEverySectionAndTheDefaultApps() throws {
        let (d, name) = try testDefaults()
        defer { d.removePersistentDomain(forName: name) }
        let c = make(d)
        #expect(c.visibleSectionIDs == ["graph", "cores", "apps"])
        #expect(c.apps == ["com.apple.ActivityMonitor"])
        #expect(c.savedEdit == c.defaultEdit)
        #expect(c.palette.override("user") == nil)
    }

    @Test func savingAppliesAtOnceAndPersists() throws {
        let (d, name) = try testDefaults()
        defer { d.removePersistentDomain(forName: name) }
        let c = make(d)
        let red = RGBAColor(red: 1, green: 0, blue: 0)
        c.save(
            DropdownEdit(
                sections: [
                    DropdownSectionState(id: "cores", isShown: true), DropdownSectionState(id: "graph", isShown: false),
                    DropdownSectionState(id: "apps", isShown: true),
                ], colors: ["user": red], apps: []))
        #expect(c.visibleSectionIDs == ["cores", "apps"])
        #expect(c.apps.isEmpty)
        #expect(c.palette.overrides["user"] == red)
        let reread = make(d)
        #expect(reread.savedEdit == c.savedEdit)
        #expect(reread.palette.color(Self.user).rgbaColor == red)
    }

    @Test func aWellWithoutAnOverrideUsesItsDefault() {
        let palette = DropdownPalette(overrides: ["user": RGBAColor(red: 0, green: 1, blue: 0)])
        #expect(palette.color(Self.user).rgbaColor == RGBAColor(red: 0, green: 1, blue: 0))
        #expect(palette.color(.sectionTitles) == .secondary)
        #expect(palette.override(DropdownColorWell.sectionTitlesID) == nil)
    }

    @Test func setShownSavesOneSectionAndKeepsTheOrder() throws {
        let (d, name) = try testDefaults()
        defer { d.removePersistentDomain(forName: name) }
        let c = make(d)
        c.setShown(false, sectionID: "cores")
        #expect(c.visibleSectionIDs == ["graph", "apps"])
        #expect(make(d).isShown("cores") == false)
    }

    @Test func appsRowListsOnlyInstalledAppsInOrder() {
        let fake = FakeApplications(installed: ["com.b": "Bee", "com.a": "Ay"])
        let apps = fake.applications(["com.a", "com.missing", "com.b"])
        #expect(apps.map(\.id) == ["com.a", "com.b"])
        #expect(apps.map(\.name) == ["Ay", "Bee"])
    }

    @Test func appsRowOpensTheClickedApp() {
        let fake = FakeApplications(installed: ["com.a": "Ay"])
        let app = fake.applications(["com.a"])[0]
        fake.open(app)
        #expect(fake.opened == ["com.a"])
    }

    @Test func workspaceFindsActivityMonitorWithItsName() throws {
        let app = try #require(WorkspaceApplications().application(bundleID: "com.apple.ActivityMonitor"))
        #expect(app.name == "Activity Monitor")
        #expect(WorkspaceApplications().application(bundleID: "invalid.gauge.no-such-app") == nil)
        #expect(WorkspaceApplications().bundleID(ofAppAt: app.url) == "com.apple.ActivityMonitor")
    }
}
