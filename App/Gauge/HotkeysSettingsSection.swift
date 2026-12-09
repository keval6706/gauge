import GaugeCore
import GaugeUI
import HotkeyKit
import SwiftUI

/// General → Hotkeys: every module on this Mac with the shortcut that opens its dropdown, or
/// None, and Edit… for the same sheet as on the module's page.
struct HotkeysSettingsSection: View {
    let model: SettingsModel
    @Environment(DropdownHotkeys.self) private var hotkeys
    /// The Edit Hotkey sheet's draft while the sheet is open.
    @State private var edit: HotkeyEditModel?
    /// The module the open sheet edits.
    @State private var editedModule: SettingsModel.Module?

    var body: some View {
        Section {
            ForEach(model.modules) { module in
                row(module)
            }
        } header: {
            Text("Hotkeys")
        } footer: {
            Text("Press a module's shortcut anywhere to open or close its dropdown.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .sheet(item: $edit) { edit in
            if let editedModule {
                EditHotkeySheet(
                    moduleName: type(of: editedModule.feature).displayName, model: edit,
                    moduleNameForHotkey: model.moduleName(forHotkey:))
            }
        }
    }

    private func row(_ module: SettingsModel.Module) -> some View {
        let name = type(of: module.feature).displayName
        let shortcut = hotkeys.hotkeys[module.id]?.displayText
        return LabeledContent {
            HStack {
                Group {
                    if let shortcut {
                        Text(verbatim: shortcut)
                    } else {
                        Text("None")
                    }
                }
                .foregroundStyle(.secondary)
                Button("Edit…") {
                    editedModule = module
                    edit = hotkeys.editModel(for: module.id)
                }
                .accessibilityLabel(Text("Edit \(String(localized: name)) Hotkey"))
            }
        } label: {
            Text(name)
        }
        .accessibilityElement(children: .contain)
    }
}
