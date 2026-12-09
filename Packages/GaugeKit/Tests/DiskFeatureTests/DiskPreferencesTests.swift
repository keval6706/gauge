import Foundation
import Testing

@testable import DiskFeature

@Suite @MainActor struct DiskPreferencesTests {
    @Test func defaultsKeepTodaysBehaviour() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let p = DiskPreferences(defaults: defaults)
        #expect(p.countsPurgeableAsFree && p.showsRemovable && p.showsNetwork && !p.showsNotMounted)
        #expect(p.activityMode == .total && p.knownVolumes.isEmpty)
    }

    @Test func changesAreStoredAndReported() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let p = DiskPreferences(defaults: defaults)
        var changes = 0
        p.onChange = { changes += 1 }
        p.countsPurgeableAsFree = false
        p.showsRemovable = false
        p.showsNetwork = false
        p.showsNotMounted = true
        p.activityMode = .perDisk
        p.knownVolumes = ["U-1": "Backup"]
        #expect(changes == 6)
        let reloaded = DiskPreferences(defaults: defaults)
        #expect(!reloaded.countsPurgeableAsFree && !reloaded.showsRemovable && !reloaded.showsNetwork)
        #expect(reloaded.showsNotMounted && reloaded.activityMode == .perDisk)
        #expect(reloaded.knownVolumes == ["U-1": "Backup"])
        #expect(defaults.string(forKey: "disk.activityMode") == "perDisk")
    }

    @Test func unreadableValuesFallBack() throws {
        let (defaults, name) = try testDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("sideways", forKey: "disk.activityMode")
        defaults.set(Data("nope".utf8), forKey: "disk.knownVolumes")
        let p = DiskPreferences(defaults: defaults)
        #expect(p.activityMode == .total && p.knownVolumes.isEmpty)
    }
}
