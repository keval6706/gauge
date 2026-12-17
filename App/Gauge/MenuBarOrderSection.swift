import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// Every menu bar item instance and spacer in menu bar order, left to right reading top to
/// bottom. Items of a module that is off stay in the list, dimmed, so they keep a place for
/// when it is turned on. Spacers can be added here, and anything but a device removed.
///
/// A row is moved by dragging it anywhere along its length (``DraggableRows``).
struct MenuBarOrderSection: View {
    let model: SettingsModel

    var body: some View {
        Section {
            MenuBarOrderList(model: model)
            LabeledContent {
                Button("Add Spacer") { model.addSpacer() }
                    .centeredInFormRow()
            } label: {
                Text("A blank gap between items.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Menu Bar Order")
        } footer: {
            Text("Drag an item to move it. Items of a module that is off are dimmed and keep their place.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

private struct MenuBarOrderList: View {
    let model: SettingsModel

    var body: some View {
        let ids = model.instances.map(\.id)
        DraggableRows(ids: ids, rowHeight: Self.rowHeight) { id in
            if let instance = model.instance(id: id) {
                row(instance, ids: ids)
            }
        }
        .onMoveRow { model.moveItem($0, to: $1) }
        // The form keeps the same inset above and below its row as at the sides. Each
        // row also has room above and below its icon, so take that back at the ends:
        // the first and last icons then sit as far from the card's edge as at the sides.
        .padding(.vertical, -Self.iconMargin)
    }

    /// The room a row keeps above and below its icon.
    private static let iconMargin = (rowHeight - SidebarIcon.Size.row.side) / 2

    private func row(_ instance: MenuBarInstance, ids: [String]) -> some View {
        let isModuleOn = instance.feature.map { model.isModuleEnabled($0.featureID) } ?? true
        return MenuBarOrderRow(
            instance: instance, style: model.options(instanceID: instance.id)?.style,
            spacerWidth: model.spacerWidth(id: instance.id), isModuleOn: isModuleOn
        )
        .contextMenu { contextMenu(instance) }
        .accessibilityActions { accessibilityActions(instance, ids: ids) }
    }

    @ViewBuilder private func contextMenu(_ instance: MenuBarInstance) -> some View {
        if instance.isSpacer {
            Picker("Width", selection: spacerWidthBinding(instance.id)) {
                Text("Narrow").tag(MenuBarSpacerWidth.narrow)
                Text("Regular").tag(MenuBarSpacerWidth.regular)
                Text("Wide").tag(MenuBarSpacerWidth.wide)
            }
        }
        if isRemovable(instance) {
            Button("Remove") { model.removeInstance(instance.id) }
        }
    }

    @ViewBuilder private func accessibilityActions(_ instance: MenuBarInstance, ids: [String]) -> some View {
        if let index = ids.firstIndex(of: instance.id) {
            if index > 0 {
                Button("Move Left") { model.moveItem(instance.id, to: index - 1) }
            }
            if index < ids.count - 1 {
                Button("Move Right") { model.moveItem(instance.id, to: index + 1) }
            }
        }
        if isRemovable(instance) {
            Button("Remove") { model.removeInstance(instance.id) }
        }
    }

    /// Spacers and instances can be removed here; devices are switched off on their page, and
    /// Combined in the sidebar.
    private func isRemovable(_ instance: MenuBarInstance) -> Bool {
        !instance.isCombined && (instance.item?.hasSettingsPage ?? true)
    }

    private func spacerWidthBinding(_ id: String) -> Binding<MenuBarSpacerWidth> {
        Binding(get: { model.spacerWidth(id: id) }, set: { model.setSpacerWidth($0, id: id) })
    }

    /// Every row is the same height, so a drag distance maps straight to a place.
    private static let rowHeight: CGFloat = 36
}

/// One instance of the menu bar order: its icon, name and style (or "Spacer" and its
/// width), dimmed while its module is off, and a handle showing the row can be dragged.
private struct MenuBarOrderRow: View {
    let instance: MenuBarInstance
    let style: MenuBarStyle?
    let spacerWidth: MenuBarSpacerWidth
    let isModuleOn: Bool

    var body: some View {
        let isPresent = instance.item?.isPresent ?? true
        // A chosen device that isn't connected is dimmed like an item that is off.
        let isActive = isModuleOn && isPresent
        HStack(spacing: 8) {
            icon
                .saturation(isActive ? 1 : 0)
            title
                .foregroundStyle(isActive ? .primary : .secondary)
            if let style, instance.item?.hasSettingsPage == true {
                Text(style.displayName)
                    .foregroundStyle(.secondary)
            } else if instance.isSpacer {
                Text(Self.name(spacerWidth))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !isPresent {
                Text("Not Connected")
                    .foregroundStyle(.secondary)
            } else if !isModuleOn {
                Text("Off")
                    .foregroundStyle(.secondary)
            }
            DragHandle()
        }
        .opacity(isActive ? 1 : Self.offOpacity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var icon: some View {
        if let item = instance.item {
            let appearance = SettingsPageAppearance.item(item)
            SidebarIcon(symbolName: appearance.symbolName, tint: appearance.tint)
        } else if instance.isCombined {
            SidebarIcon(
                symbolName: SettingsPageAppearance.combined.symbolName, tint: SettingsPageAppearance.combined.tint)
        } else {
            SidebarIcon(symbolName: "arrow.left.and.right", tint: .gray)
        }
    }

    @ViewBuilder private var title: some View {
        if let item = instance.item {
            Text(item.title)
        } else if instance.isCombined {
            Text("Combined")
        } else {
            Text("Spacer")
        }
    }

    private static func name(_ width: MenuBarSpacerWidth) -> LocalizedStringKey {
        switch width {
        case .narrow: "Narrow"
        case .regular: "Regular"
        case .wide: "Wide"
        }
    }

    private static let offOpacity = 0.6
}
