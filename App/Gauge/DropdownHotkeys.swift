import GaugeCore
import HotkeyKit
import Observation

/// One global hotkey per module, opening and closing its dropdown from any app, and one for
/// the Combined dropdown. None is set out of the box; the user records them on a module's
/// page, on the Combined page or in General → Hotkeys.
///
/// Each is stored by `KeyboardShortcuts` under ``name(for:)``, "dropdown.<module id>", or
/// ``combinedName``, "dropdown.combined".
@MainActor
@Observable
final class DropdownHotkeys {
    /// The saved hotkeys, by module, for Settings to list.
    private(set) var hotkeys: [FeatureID: Hotkey] = [:]
    /// The Combined dropdown's saved hotkey.
    private(set) var combinedHotkey: Hotkey?

    /// The modules that can have a hotkey, in feature order.
    @ObservationIgnored let featureIDs: [FeatureID]
    @ObservationIgnored private let center: HotkeyCenter
    /// Where the hotkeys are read and saved: the center, or a test's store.
    @ObservationIgnored private let store: any HotkeyStoring

    init(featureIDs: [FeatureID], center: HotkeyCenter = .shared, store: (any HotkeyStoring)? = nil) {
        self.featureIDs = featureIDs
        self.center = center
        self.store = store ?? center
        refresh()
    }

    /// The hotkey name of a module's dropdown.
    static func name(for featureID: FeatureID) -> String {
        "dropdown.\(featureID.rawValue)"
    }

    /// The hotkey name of the Combined dropdown.
    static let combinedName = "dropdown.\(MenuBarInstanceID.combinedID)"

    /// Every hotkey name, the modules' then Combined's; a hotkey may be used by only one.
    var names: [String] { featureIDs.map(Self.name(for:)) + [Self.combinedName] }

    /// The module whose hotkey name is `name`, if any.
    func featureID(forName name: String) -> FeatureID? {
        featureIDs.first { Self.name(for: $0) == name }
    }

    /// Makes each module's hotkey call `toggle` with the module, and the Combined hotkey call
    /// `toggleCombined`, from any app.
    func register(
        toggle: @escaping @MainActor (FeatureID) -> Void, toggleCombined: @escaping @MainActor () -> Void = {}
    ) {
        let actions = featureIDs.map { id in (Self.name(for: id), { @MainActor in toggle(id) }) }
        center.setActions(Dictionary(uniqueKeysWithValues: actions + [(Self.combinedName, toggleCombined)]))
    }

    /// The Edit Hotkey sheet's draft for `featureID`. When the sheet ends, the list is
    /// refreshed; the package registers a saved hotkey itself.
    func editModel(for featureID: FeatureID) -> HotkeyEditModel {
        editModel(name: Self.name(for: featureID))
    }

    /// The Edit Hotkey sheet's draft for the Combined dropdown.
    func combinedEditModel() -> HotkeyEditModel {
        editModel(name: Self.combinedName)
    }

    private func editModel(name: String) -> HotkeyEditModel {
        HotkeyEditModel(name: name, otherNames: names, store: store) { [weak self] in
            self?.refresh()
        }
    }

    private func refresh() {
        hotkeys = Dictionary(
            uniqueKeysWithValues: featureIDs.compactMap { id in
                store.hotkey(named: Self.name(for: id)).map { (id, $0) }
            })
        combinedHotkey = store.hotkey(named: Self.combinedName)
    }
}
