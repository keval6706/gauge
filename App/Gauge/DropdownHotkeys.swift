import GaugeCore
import HotkeyKit
import Observation

/// One global hotkey per module, opening and closing its dropdown from any app. None is set
/// out of the box; the user records them on a module's page or in General → Hotkeys.
///
/// Each is stored by `KeyboardShortcuts` under ``name(for:)``, "dropdown.<module id>".
@MainActor
@Observable
final class DropdownHotkeys {
    /// The saved hotkeys, by module, for Settings to list.
    private(set) var hotkeys: [FeatureID: Hotkey] = [:]

    /// The modules that can have a hotkey, in feature order.
    @ObservationIgnored let featureIDs: [FeatureID]
    @ObservationIgnored private let center: HotkeyCenter

    init(featureIDs: [FeatureID], center: HotkeyCenter = .shared) {
        self.featureIDs = featureIDs
        self.center = center
        refresh()
    }

    /// The hotkey name of a module's dropdown.
    static func name(for featureID: FeatureID) -> String {
        "dropdown.\(featureID.rawValue)"
    }

    /// The module whose hotkey name is `name`, if any.
    func featureID(forName name: String) -> FeatureID? {
        featureIDs.first { Self.name(for: $0) == name }
    }

    /// Makes each module's hotkey call `toggle` with the module, from any app.
    func register(toggle: @escaping @MainActor (FeatureID) -> Void) {
        let actions = featureIDs.map { id in (Self.name(for: id), { @MainActor in toggle(id) }) }
        center.setActions(Dictionary(uniqueKeysWithValues: actions))
    }

    /// The Edit Hotkey sheet's draft for `featureID`. When the sheet ends, the list is
    /// refreshed; the package registers a saved hotkey itself.
    func editModel(for featureID: FeatureID) -> HotkeyEditModel {
        HotkeyEditModel(
            name: Self.name(for: featureID), otherNames: featureIDs.map(Self.name(for:)), store: center
        ) { [weak self] in
            self?.refresh()
        }
    }

    private func refresh() {
        hotkeys = Dictionary(
            uniqueKeysWithValues: featureIDs.compactMap { id in
                center.hotkey(named: Self.name(for: id)).map { (id, $0) }
            })
    }
}
