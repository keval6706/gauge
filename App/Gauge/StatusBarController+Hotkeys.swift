import AppKit
import GaugeCore

// MARK: - Dropdown hotkeys

extension StatusBarController {
    /// The module of the shown instance `id`; nil for spacers and instances not shown.
    func featureID(ofShownInstance id: String) -> FeatureID? {
        entries[id]?.feature.featureID
    }

    /// The modules with a shown instance, whose dropdown hotkeys can do something.
    var modulesWithShownInstance: Set<FeatureID> {
        Set(displayedItemIDs.compactMap(featureID(ofShownInstance:)))
    }

    /// Tells ``onShownModulesChange`` which modules have a shown instance and whether the
    /// Combined item is shown, after the menu bar changed.
    func reportShownModules() {
        onShownModulesChange?(modulesWithShownInstance, combined != nil)
    }

    /// The instance a module's dropdown hotkey opens: its first shown instance in menu bar
    /// order, or nil when none of its items is in the menu bar.
    func dropdownHotkeyTarget(featureID: FeatureID) -> String? {
        displayedItemIDs.first { self.featureID(ofShownInstance: $0) == featureID }
    }

    /// What a module's dropdown hotkey does: closes the module's dropdown if it is open (from
    /// any of its instances), else opens it from ``dropdownHotkeyTarget(featureID:)``,
    /// closing any other dropdown first. While monitoring is paused the dropdown opens on
    /// the last values, as a click does. Returns false, doing nothing, when the module has no
    /// shown instance.
    @discardableResult
    func toggleDropdown(featureID: FeatureID) -> Bool {
        guard let target = dropdownHotkeyTarget(featureID: featureID) else { return false }
        let open = shownDropdownIDs.first { self.featureID(ofShownInstance: $0) == featureID }
        toggleDropdown(itemID: open ?? target)
        return true
    }
}
