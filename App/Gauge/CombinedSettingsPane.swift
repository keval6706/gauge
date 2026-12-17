import GaugeCore
import GaugeUI
import HotkeyKit
import SwiftUI

/// The Combined page: a live preview of the Combined item, the readings it shows (switch,
/// drag to reorder, options), the modules its dropdown stacks, and its hotkey.
struct CombinedSettingsPane: View {
    let model: SettingsModel
    @Environment(DropdownHotkeys.self) private var hotkeys
    /// The Edit Hotkey sheet's draft while the sheet is open.
    @State private var hotkeyEdit: HotkeyEditModel?
    /// The reading whose options popover is open.
    @State private var optionsEntryID: String?

    private var combined: CombinedSettingsModel { model.combined }

    var body: some View {
        Form {
            Section {
                SettingsPageHeader(appearance: .combined)
            }
            preview
            menuBarSection
            dropdownSection
            hotkeySection
        }
        .formStyle(.grouped)
    }

    // MARK: - Preview

    private var preview: some View {
        Section {
            let entries = combined.labelEntries
            HStack {
                Spacer()
                if entries.isEmpty {
                    Text("Choose readings below.")
                        .foregroundStyle(.secondary)
                } else {
                    CombinedMenuBarLabel(entries: entries)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .menuBarSurface()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Combined"))
                        .accessibilityValue(Text(verbatim: CombinedLayout.accessibilityValue(entries)))
                }
                Spacer()
            }
        } header: {
            Text("Preview")
        } footer: {
            if !combined.isEnabled {
                Text("Combined is off. Turn it on in the sidebar to show it in the menu bar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if combined.isOnWithoutReadings {
                Text("Combined has no readings to show, so it isn't in the menu bar. Turn at least one on below.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - In the Menu Bar

    private var menuBarSection: some View {
        Section {
            let ids = combined.rows.map(\.id)
            DraggableRows(ids: ids, rowHeight: Self.rowHeight) { id in
                if let row = combined.rows.first(where: { $0.id == id }) {
                    readingRow(row)
                }
            }
            .onMoveRow { id, index in
                guard let source = ids.firstIndex(of: id) else { return }
                combined.moveRows(fromOffsets: [source], toOffset: Self.listOffset(from: source, to: index))
            }
            .formListRows()
        } header: {
            Text("In the Menu Bar")
        } footer: {
            Text("Turn on the readings to show, left to right; drag to reorder. Modules that are off are left out.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func readingRow(_ row: CombinedLabelEntry) -> some View {
        let isIncluded = combined.isIncluded(row.id)
        let name = Text("\(Text(row.item.title)), \(Text(row.entry.style.displayName))")
        return HStack {
            name
                .accessibilityHidden(true)
            Spacer()
            if isIncluded {
                Button("Options…") { optionsEntryID = row.id }
                    .controlSize(.small)
                    .accessibilityLabel(Text("\(name) Options"))
                    .popover(isPresented: optionsBinding(row.id), arrowEdge: .trailing) {
                        InstanceOptionsView(model: model, combinedEntryID: row.id)
                    }
            }
            Toggle(isOn: Binding(get: { isIncluded }, set: { combined.setIncluded($0, entry: row.entry) })) {
                name
            }
            .settingsSwitch()
            DragHandle()
        }
        .accessibilityActions {
            if isIncluded, let index = combined.includedIDs.firstIndex(of: row.id) {
                if index > 0 {
                    Button("Move Up") { combined.moveEntry(row.id, by: -1) }
                }
                if index < combined.includedIDs.count - 1 {
                    Button("Move Down") { combined.moveEntry(row.id, by: 1) }
                }
            }
        }
    }

    /// Every reading and module row is the same height, so a drag distance maps to a place.
    private static let rowHeight: CGFloat = 36

    /// The `toOffset` a list's move takes for a row dragged from `source` to `index`: past
    /// itself when moving down.
    static func listOffset(from source: Int, to index: Int) -> Int {
        index > source ? index + 1 : index
    }

    private func optionsBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { optionsEntryID == id }, set: { if !$0, optionsEntryID == id { optionsEntryID = nil } })
    }

    // MARK: - In the Dropdown

    private var dropdownSection: some View {
        Section {
            let ids = combined.dropdownRows.map(\.featureID.rawValue)
            DraggableRows(ids: ids, rowHeight: Self.rowHeight) { id in
                if let feature = combined.dropdownRows.first(where: { $0.featureID.rawValue == id }) {
                    HStack(spacing: 8) {
                        dropdownRow(feature)
                        DragHandle()
                    }
                }
            }
            .onMoveRow { id, index in
                guard let source = ids.firstIndex(of: id) else { return }
                combined.moveDropdownRows(fromOffsets: [source], toOffset: Self.listOffset(from: source, to: index))
            }
            .formListRows()
        } header: {
            Text("In the Dropdown")
        } footer: {
            Text("Each module shows its first dropdown section. Click a module's name there for its full dropdown.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func dropdownRow(_ feature: any Feature) -> some View {
        let id = feature.featureID
        let isIncluded = combined.dropdownIDs.contains(id)
        let binding = Binding(get: { isIncluded }, set: { combined.setDropdownIncluded($0, featureID: id) })
        return Toggle(isOn: binding) {
            Label {
                Text(type(of: feature).displayName)
            } icon: {
                GaugeSymbol(type(of: feature).symbolName)
                    .frame(width: 15, height: 15)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .accessibilityActions {
            if isIncluded, let index = combined.dropdownIDs.firstIndex(of: id) {
                if index > 0 {
                    Button("Move Up") { combined.moveDropdownModule(id, by: -1) }
                }
                if index < combined.dropdownIDs.count - 1 {
                    Button("Move Down") { combined.moveDropdownModule(id, by: 1) }
                }
            }
        }
    }

    // MARK: - Hotkey

    private var hotkeySection: some View {
        Section("Hotkey") {
            LabeledContent {
                HStack {
                    Group {
                        if let shortcut = hotkeys.combinedHotkey {
                            Text(verbatim: shortcut.displayText)
                        } else {
                            Text("None")
                        }
                    }
                    .foregroundStyle(.secondary)
                    Button("Edit…") { hotkeyEdit = hotkeys.combinedEditModel() }
                        .accessibilityLabel(Text("Edit Combined Hotkey"))
                        .centeredInFormRow()
                }
            } label: {
                Text("Shortcut")
            }
            .accessibilityElement(children: .contain)
        }
        .sheet(item: $hotkeyEdit) { edit in
            EditHotkeySheet(
                moduleName: HotkeysSettingsSection.combinedName, model: edit,
                moduleNameForHotkey: model.moduleName(forHotkey:))
        }
    }
}

extension View {
    /// The small switch Settings uses beside a row's own label: the label stays for
    /// VoiceOver but isn't drawn twice.
    fileprivate func settingsSwitch() -> some View {
        toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
            .fixedSize()
    }
}
