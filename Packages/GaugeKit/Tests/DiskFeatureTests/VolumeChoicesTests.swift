import Foundation
import GaugeCore
import GaugeUI
import Testing

@testable import DiskFeature

@Suite @MainActor struct VolumeChoicesTests {
    private struct Fixture {
        let choices: VolumeChoices
        let settings: SettingsStore
        let preferences: DiskPreferences
    }

    private func choices(_ test: String = #function) throws -> Fixture {
        let (defaults, _) = try testDefaults(test)
        let settings = SettingsStore(defaults: defaults)
        let preferences = DiskPreferences(defaults: defaults)
        return Fixture(
            choices: VolumeChoices(settings: settings, preferences: preferences), settings: settings,
            preferences: preferences)
    }

    @Test func itemIDsComeFromTheVolumeUUID() {
        #expect(VolumeChoices.itemID("U-1") == "disk.volume.U-1")
        #expect(VolumeChoices.uuid(fromItemID: "disk.volume.U-1") == "U-1")
        #expect(VolumeChoices.uuid(fromItemID: "disk") == nil)
    }

    @Test func choosingSavesTheItemAndReports() throws {
        let f = try choices()
        let (c, settings) = (f.choices, f.settings)
        var changes = 0
        c.onChange = { changes += 1 }
        c.remember([volume("Backup", uuid: "U-1"), volume("Archive", uuid: "U-2")])
        #expect(c.chosenIDs.isEmpty)
        c.setChosen(true, "U-1")
        c.setChosen(true, "U-2")
        c.setChosen(true, "U-2")
        #expect(changes == 2 && c.chosenIDs == ["U-2", "U-1"])
        #expect(settings.isEnabled(itemID: "disk.volume.U-1", default: false))
        c.setChosen(false, "U-1")
        #expect(c.chosenIDs == ["U-2"] && changes == 3)
    }

    @Test func startupSwitchIsTheDiskItem() throws {
        let f = try choices()
        let (c, settings) = (f.choices, f.settings)
        #expect(!c.showsStartup)
        c.showsStartup = true
        #expect(settings.isEnabled(itemID: "disk", default: false) && c.showsStartup)
    }

    @Test func rememberKeepsNamesAndReportsRenames() throws {
        let f = try choices()
        let (c, preferences) = (f.choices, f.preferences)
        #expect(c.remember([volume("Backup", uuid: "U-1"), volume("No UUID"), startup()]))
        #expect(preferences.knownVolumes == ["U-1": "Backup"])
        #expect(!c.remember([volume("Backup", uuid: "U-1")]))
        #expect(c.remember([volume("Backup 2", uuid: "U-1")]))
        #expect(c.name("U-1") == "Backup 2")
    }

    @Test func rememberForgetsUnchosenAbsentVolumesPastTheCap() throws {
        let f = try choices()
        let (c, preferences) = (f.choices, f.preferences)
        let many = (0..<VolumeChoices.maxRemembered).map { volume("V\($0)", uuid: String(format: "U-%03d", $0)) }
        c.remember(many)
        c.setChosen(true, "U-000")
        c.remember([volume("New", uuid: "U-new")])
        #expect(preferences.knownVolumes.count == VolumeChoices.maxRemembered)
        #expect(preferences.knownVolumes["U-000"] != nil && preferences.knownVolumes["U-001"] == nil)
        #expect(preferences.knownVolumes["U-new"] == "New")
    }

    @Test func rowsPutStartupFirstThenMountedAndChosenVolumesByName() throws {
        let c = try choices().choices
        c.remember([volume("Zed", uuid: "U-Z"), volume("Away", uuid: "U-A")])
        c.setChosen(true, "U-A")
        let rows = VolumeChoiceRows.rows(
            volumes: [startup(), volume("Zed", uuid: "U-Z"), volume("Beta", uuid: "U-B"), volume("No UUID")],
            choices: c)
        #expect(rows.map(\.name) == ["Macintosh HD", "Away", "Beta", "Zed"])
        #expect(rows.map(\.isMounted) == [true, false, true, true])
        #expect(rows.first?.id == VolumeChoiceRows.startupRowID)
    }
}
