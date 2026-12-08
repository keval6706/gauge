import SwiftUI

/// Every menu bar item in menu bar order, left to right reading top to bottom. Dragging a
/// row onto another moves it there, in this list and in the menu bar. Items that are off
/// stay in the list, dimmed, so they keep a place for when they are turned on.
struct MenuBarOrderSection: View {
    let model: SettingsModel

    /// The row a dragged item is over, highlighted to show where it will go.
    @State private var targetID: String?

    var body: some View {
        Section {
            ForEach(model.entries) { entry in
                row(entry)
            }
        } header: {
            Text("Menu Bar Order")
        } footer: {
            Text("Drag an item to move it. Items that are off are dimmed and keep their place.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func row(_ entry: SettingsModel.Entry) -> some View {
        MenuBarOrderRow(entry: entry, isEnabled: model.isEnabled(entry.item))
            .listRowBackground(targetID == entry.id ? Color.accentColor.opacity(0.15) : nil)
            .draggable(entry.id) {
                MenuBarOrderRow(entry: entry, isEnabled: model.isEnabled(entry.item))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(width: Self.dragPreviewWidth)
                    .background(.background, in: .rect(cornerRadius: 6))
            }
            .dropDestination(for: String.self) { ids, _ in
                guard let id = ids.first, model.entry(id: id) != nil else { return false }
                withAnimation(.snappy) { model.moveItem(id, onto: entry.id) }
                return true
            } isTargeted: { isTargeted in
                if isTargeted {
                    targetID = entry.id
                } else if targetID == entry.id {
                    targetID = nil
                }
            }
            .accessibilityActions {
                if let neighbour = neighbour(of: entry.id, offset: -1) {
                    Button("Move Left") { model.moveItem(entry.id, onto: neighbour) }
                }
                if let neighbour = neighbour(of: entry.id, offset: 1) {
                    Button("Move Right") { model.moveItem(entry.id, onto: neighbour) }
                }
            }
    }

    /// The id of the item `offset` places from `id`, if there is one.
    private func neighbour(of id: String, offset: Int) -> String? {
        let ids = model.entries.map(\.id)
        guard let index = ids.firstIndex(of: id), ids.indices.contains(index + offset) else { return nil }
        return ids[index + offset]
    }

    private static let dragPreviewWidth: CGFloat = 280
}

/// One item of the menu bar order: its icon and name, dimmed while it is off, and a
/// handle showing the row can be dragged.
private struct MenuBarOrderRow: View {
    let entry: SettingsModel.Entry
    let isEnabled: Bool

    var body: some View {
        let appearance = SettingsPageAppearance.item(entry.item)
        HStack(spacing: 8) {
            SidebarIcon(symbolName: appearance.symbolName, tint: appearance.tint)
                .saturation(isEnabled ? 1 : 0)
            appearance.title
                .foregroundStyle(isEnabled ? .primary : .secondary)
            Spacer()
            if !isEnabled {
                Text("Off")
                    .foregroundStyle(.secondary)
            }
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .opacity(isEnabled ? 1 : Self.offOpacity)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private static let offOpacity = 0.6
}
