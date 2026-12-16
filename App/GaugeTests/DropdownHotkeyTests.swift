import AppKit
import Foundation
import GaugeCore
import GaugeUI
import HotkeyKit
import SwiftUI
import Testing

@testable import Gauge

/// Pins where a module's dropdown hotkey goes: the module's first shown instance in menu bar
/// order, nowhere when it has none, and the same while monitoring is paused.
///
/// Serialized because every test shares one stable defaults suite, cleared in `init` and `deinit`.
@MainActor
@Suite(.serialized)
final class DropdownHotkeyTests {
    private let defaults: UserDefaults
    private let settings: SettingsStore

    init() {
        defaults = UserDefaults(suiteName: Self.suiteName) ?? .standard
        defaults.removePersistentDomain(forName: Self.suiteName)
        settings = SettingsStore(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private nonisolated static let suiteName = "test.gauge.DropdownHotkeyTests"

    private func controller() -> StatusBarController {
        StatusBarController(
            features: [HotkeyFeatureA(), HotkeyFeatureB()], settings: settings, sampler: Sampler(),
            activator: HotkeyQuietActivator())
    }

    @Test func namesEachModulesHotkey() {
        #expect(DropdownHotkeys.name(for: "cpu") == "dropdown.cpu")
    }

    @Test func targetsTheModulesFirstShownInstanceInMenuBarOrder() {
        settings.setInstanceIDs(["a1", "a1#2"], templateID: "a1")
        settings.menuBarOrder = ["b1", "a2", "a1#2", "a1"]
        let controller = controller()
        controller.reload()
        #expect(controller.dropdownHotkeyTarget(featureID: HotkeyFeatureA.id) == "a2")
        settings.setEnabled(false, itemID: "a2")
        controller.reload()
        #expect(controller.dropdownHotkeyTarget(featureID: HotkeyFeatureA.id) == "a1#2")
        #expect(controller.dropdownHotkeyTarget(featureID: HotkeyFeatureB.id) == "b1")
    }

    @Test func aModuleWithNoShownInstanceDoesNothing() async {
        let controller = controller()
        settings.setModuleEnabled(false, HotkeyFeatureB.id)
        controller.reload()
        try? await Task.sleep(for: .milliseconds(300))
        #expect(controller.dropdownHotkeyTarget(featureID: HotkeyFeatureB.id) == nil)
        #expect(!controller.toggleDropdown(featureID: HotkeyFeatureB.id))
        #expect(controller.shownDropdownIDs.isEmpty)
        #expect(!controller.toggleDropdown(featureID: "missing"))
    }

    /// Pressing opens the module's dropdown, closing another module's; pressing again closes it.
    @Test func togglesTheModulesDropdown() async {
        let controller = controller()
        controller.reload()
        try? await Task.sleep(for: .milliseconds(300))
        controller.toggleDropdown(itemID: "b1")
        #expect(await settles { controller.shownDropdownIDs == ["b1"] })
        #expect(controller.toggleDropdown(featureID: HotkeyFeatureA.id))
        #expect(await settles { controller.shownDropdownIDs == ["a1"] })
        #expect(controller.toggleDropdown(featureID: HotkeyFeatureA.id))
        #expect(await settles { controller.shownDropdownIDs.isEmpty })
    }

    /// With the module's dropdown open from another of its instances, the hotkey closes it.
    @Test func closesTheModulesDropdownOpenFromAnotherInstance() async {
        let controller = controller()
        controller.reload()
        try? await Task.sleep(for: .milliseconds(300))
        controller.toggleDropdown(itemID: "a2")
        #expect(await settles { controller.shownDropdownIDs == ["a2"] })
        controller.toggleDropdown(featureID: HotkeyFeatureA.id)
        #expect(await settles { controller.shownDropdownIDs.isEmpty })
    }

    @Test func opensWhileMonitoringIsPaused() async {
        let controller = controller()
        controller.reload()
        try? await Task.sleep(for: .milliseconds(300))
        controller.pause.toggle()
        controller.toggleDropdown(featureID: HotkeyFeatureB.id)
        #expect(await settles { controller.shownDropdownIDs == ["b1"] })
        controller.toggleDropdown(featureID: HotkeyFeatureB.id)
        #expect(await settles { controller.shownDropdownIDs.isEmpty })
        controller.pause.toggle()
    }

    /// Only the hotkeys of modules with a shown instance are registered, so the others don't
    /// swallow their key in every app; Combined's only while it is shown.
    @Test func registersOnlyTheHotkeysOfShownModules() {
        var registered: [[String]] = []
        let hotkeys = DropdownHotkeys(
            featureIDs: [HotkeyFeatureA.id, HotkeyFeatureB.id], store: HotkeyMemoryStore(),
            setActions: { registered.append($0.keys.sorted()) })
        hotkeys.register(toggle: { _ in })
        #expect(registered.last == [])
        hotkeys.activate(modules: [HotkeyFeatureA.id], combined: false)
        #expect(registered.last == ["dropdown.hotkeyA"])
        hotkeys.activate(modules: [HotkeyFeatureA.id, HotkeyFeatureB.id], combined: true)
        #expect(registered.last == ["dropdown.combined", "dropdown.hotkeyA", "dropdown.hotkeyB"])
        hotkeys.activate(modules: [], combined: false)
        #expect(registered.last == [])
    }

    /// A feature's own shortcut, such as Next Sound Output, is registered whether or not its
    /// module shows anything, and counts as taken when another shortcut is recorded.
    @Test func registersFeatureShortcutsAlways() {
        var registered: [String: @MainActor () -> Void] = [:]
        var ran = 0
        let shortcut = FeatureShortcut(id: "sound.nextOutput", title: "Next Sound Output") { ran += 1 }
        let hotkeys = DropdownHotkeys(
            featureIDs: [HotkeyFeatureA.id], shortcuts: [shortcut], store: HotkeyMemoryStore(),
            setActions: { registered = $0 })
        hotkeys.register(toggle: { _ in })
        #expect(registered.keys.sorted() == ["sound.nextOutput"])
        registered["sound.nextOutput"]?()
        #expect(ran == 1)
        hotkeys.activate(modules: [HotkeyFeatureA.id], combined: false)
        #expect(registered.keys.sorted() == ["dropdown.hotkeyA", "sound.nextOutput"])
        #expect(hotkeys.names.contains("sound.nextOutput"))
    }

    /// The menu bar reports which modules have a shown instance after every reload.
    @Test func reportsTheModulesWithAShownInstance() {
        let controller = controller()
        var reported: (modules: Set<FeatureID>, combined: Bool)?
        controller.onShownModulesChange = { reported = ($0, $1) }
        controller.reload()
        #expect(reported?.modules == [HotkeyFeatureA.id, HotkeyFeatureB.id])
        #expect(reported?.combined == false)
        settings.setModuleEnabled(false, HotkeyFeatureB.id)
        controller.reload()
        #expect(reported?.modules == [HotkeyFeatureA.id])
        settings.setEnabled(false, itemID: "a1")
        settings.setEnabled(false, itemID: "a2")
        controller.reload()
        #expect(reported?.modules == [])
    }

    /// Waits up to two seconds, letting the run loop turn, for `condition` to hold.
    private func settles(_ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return true
    }
}

/// A module with two items, a1 and a2, both on by default.
@MainActor
private final class HotkeyFeatureA: Feature {
    static let id: FeatureID = "hotkeyA"
    static let displayName: LocalizedStringResource = "A"
    static let symbolName = "circle"

    let isAvailable = true

    var menuBarItems: [MenuBarItem] { ["a1", "a2"].map(makeItem) }
    var detailView: AnyView { AnyView(Color.clear.frame(width: 100, height: 40)) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}

/// A module with one item, b1, on by default.
@MainActor
private final class HotkeyFeatureB: Feature {
    static let id: FeatureID = "hotkeyB"
    static let displayName: LocalizedStringResource = "B"
    static let symbolName = "circle"

    let isAvailable = true

    var menuBarItems: [MenuBarItem] { [makeItem("b1")] }
    var detailView: AnyView { AnyView(Color.clear.frame(width: 100, height: 40)) }
    var settingsView: AnyView? { nil }
    func start(sampler: Sampler) {}
    func stop() {}
    func detailDidOpen() {}
    func detailDidClose() {}
}

@MainActor private func makeItem(_ id: String) -> MenuBarItem {
    MenuBarItem(
        id: id, title: "Item", caption: "Item", symbolName: "circle", tint: .gray, defaultEnabled: true,
        reading: { MenuBarReading(valueText: "1", fraction: nil, warningValue: nil) })
}

/// Keeps hotkeys in memory.
@MainActor
private final class HotkeyMemoryStore: HotkeyStoring {
    private var hotkeys: [String: Hotkey] = [:]
    func hotkey(named name: String) -> Hotkey? { hotkeys[name] }
    func setHotkey(_ hotkey: Hotkey?, named name: String) { hotkeys[name] = hotkey }
}

/// Opens dropdowns without activating the test host or moving focus.
@MainActor
private final class HotkeyQuietActivator: DropdownActivating {
    func activateApp() {}
    func makeKey(_ window: NSWindow?) {}
    func returnFocus() {}
}
