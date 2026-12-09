import GaugeCore
import GaugeUI
import HotkeyKit
import SwiftUI

/// General → Hotkeys: every module on this Mac, then Combined, with the shortcut that opens
/// its dropdown, or None, and Edit… for the same sheet as on its page.
struct HotkeysSettingsSection: View {
    let model: SettingsModel
    @Environment(DropdownHotkeys.self) private var hotkeys
    /// The Edit Hotkey sheet's draft while the sheet is open.
    @State private var edit: HotkeyEditModel?
    /// The name of the dropdown the open sheet edits.
    @State private var editedName: LocalizedStringResource?

    var body: some View {
        Section {
            ForEach(model.modules) { module in
                let name = type(of: module.feature).displayName
                row(name: name, shortcut: hotkeys.hotkeys[module.id]) {
                    editedName = name
                    edit = hotkeys.editModel(for: module.id)
                }
            }
            row(name: Self.combinedName, shortcut: hotkeys.combinedHotkey) {
                editedName = Self.combinedName
                edit = hotkeys.combinedEditModel()
            }
        } header: {
            Text("Hotkeys")
        } footer: {
            Text("Press a module's shortcut anywhere to open or close its dropdown.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .sheet(item: $edit) { edit in
            if let editedName {
                EditHotkeySheet(moduleName: editedName, model: edit, moduleNameForHotkey: model.moduleName(forHotkey:))
            }
        }
    }

    static let combinedName: LocalizedStringResource = "Combined"

    private func row(name: LocalizedStringResource, shortcut: Hotkey?, edit: @escaping () -> Void) -> some View {
        LabeledContent {
            HStack {
                Group {
                    if let shortcut {
                        Text(verbatim: shortcut.displayText)
                    } else {
                        Text("None")
                    }
                }
                .foregroundStyle(.secondary)
                Button("Edit…", action: edit)
                    .accessibilityLabel(Text("Edit \(String(localized: name)) Hotkey"))
            }
        } label: {
            Text(name)
        }
        .accessibilityElement(children: .contain)
    }
}
