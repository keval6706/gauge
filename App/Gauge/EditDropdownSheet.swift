import AppKit
import GaugeCore
import GaugeUI
import SwiftUI
import UniformTypeIdentifiers

/// The Edit Dropdown sheet of a module page: which sections the module's dropdown shows and
/// in what order, its colours, and the apps row. Edits apply only on Save.
struct EditDropdownSheet: View {
    let moduleName: LocalizedStringResource
    @State var model: EditDropdownModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(String(localized: moduleName)) Dropdown")
                    .font(.headline)
                Text("Choose what the dropdown shows, in what order and in which colours.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 16) {
                sections
                    .frame(width: 240)
                Form {
                    colors
                    appsRow
                }
                .formStyle(.grouped)
                .frame(minWidth: 300)
            }
            .frame(height: 360)
            footer
        }
        .padding(20)
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Sections").font(.subheadline.weight(.semibold))
            ScrollView {
                DraggableRows(ids: model.draft.sections.map(\.id), rowHeight: Self.sectionRowHeight) { id in
                    if let state = model.draft.sections.first(where: { $0.id == id }) {
                        sectionRow(state)
                    }
                }
                .onMoveRow { model.moveSection($0, to: $1) }
                .padding(.horizontal, 10)
            }
            .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
            Text("Drag sections to reorder them.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// A section's name, a switch that shows or hides it, and a drag handle.
    private func sectionRow(_ state: DropdownSectionState) -> some View {
        let title = model.section(state.id)?.title ?? LocalizedStringResource(stringLiteral: state.id)
        return HStack(spacing: 8) {
            Text(title)
                .foregroundStyle(state.isShown ? .primary : .secondary)
            Spacer(minLength: 8)
            Toggle(isOn: Binding(get: { state.isShown }, set: { model.setShown($0, sectionID: state.id) })) {
                Text(title)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
            DragHandle()
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Move Up")) { model.moveSection(state.id, by: -1) }
        .accessibilityAction(named: Text("Move Down")) { model.moveSection(state.id, by: 1) }
    }

    /// Every section row is the same height, so a drag distance maps straight to a place.
    private static let sectionRowHeight: CGFloat = 32

    private var colors: some View {
        Section("Colours") {
            ForEach(model.customization.colorWells) { well in
                ColorPicker(selection: colorBinding(well), supportsOpacity: false) {
                    Text(well.title)
                }
            }
        }
    }

    private func colorBinding(_ well: DropdownColorWell) -> Binding<Color> {
        Binding(
            get: { model.color(well)?.color ?? well.defaultColor },
            set: { model.setColor($0.rgbaColor, wellID: well.id) })
    }

    private var appsRow: some View {
        Section {
            HStack(spacing: 8) {
                ForEach(model.resolvedApps) { app in
                    appIcon(app)
                }
                if model.resolvedApps.isEmpty {
                    Text("No apps").foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 36)
            HStack(spacing: 4) {
                Button {
                    chooseApp()
                } label: {
                    Image(systemName: "plus").frame(width: Self.appButtonSide, height: Self.appButtonSide)
                }
                .accessibilityLabel(Text("Add App"))
                Button {
                    if let selected = model.selectedAppID { model.removeApp(selected) }
                } label: {
                    Image(systemName: "minus").frame(width: Self.appButtonSide, height: Self.appButtonSide)
                }
                .accessibilityLabel(Text("Remove App"))
                .disabled(model.selectedAppID == nil)
                .help(Text("Select an app above to remove it."))
                Spacer()
            }
        } header: {
            Text("Apps Row")
        } footer: {
            Text("Apps shown at the bottom of the dropdown; click one there to open it.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    /// The + and − buttons' symbol box: the same for both, so the shorter minus symbol
    /// doesn't make a shorter button.
    private static let appButtonSide: CGFloat = 14

    private func appIcon(_ app: ResolvedApplication) -> some View {
        let isSelected = model.selectedAppID == app.id
        return Image(nsImage: app.icon)
            .resizable()
            .frame(width: 28, height: 28)
            .padding(3)
            .background(
                isSelected ? Color.accentColor.opacity(0.3) : .clear,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .contentShape(Rectangle())
            .onTapGesture { model.selectedAppID = app.id }
            .help(app.name)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: app.name))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.selectedAppID = app.id }
    }

    /// Asks for an app in /Applications and adds it.
    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(filePath: "/Applications", directoryHint: .isDirectory)
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.prompt = String(localized: "Add")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.addApp(at: url)
    }

    private var footer: some View {
        HStack {
            Button("Reset") { model.reset() }
                .help(Text("Go back to the standard sections, colours and apps. Nothing changes until you save."))
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Save") {
                model.save()
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
        }
    }
}
