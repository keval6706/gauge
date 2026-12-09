import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// Every menu bar item instance and spacer in menu bar order, left to right reading top to
/// bottom. Items of a module that is off stay in the list, dimmed, so they keep a place for
/// when it is turned on. Spacers can be added here, and anything but a device removed.
///
/// A row is moved by dragging it anywhere along its length: it follows the pointer, the
/// other rows slide aside to show where it will go, and it settles there on release. The
/// rows are drawn by this view in one form row, rather than as form rows, so the drag is
/// a plain gesture: it can't miss a drop target, and nothing leaves the window.
struct MenuBarOrderSection: View {
    let model: SettingsModel

    var body: some View {
        Section {
            MenuBarOrderList(model: model)
            LabeledContent {
                Button("Add Spacer") { model.addSpacer() }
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

    /// The row being dragged: where it started and how far the pointer has moved.
    private struct Drag: Equatable {
        let id: String
        let start: Int
        var offset: CGFloat
    }

    @State private var drag: Drag?

    var body: some View {
        let ids = model.instances.map(\.id)
        let order = displayedOrder(ids)
        VStack(spacing: 0) {
            ForEach(Array(order.enumerated()), id: \.element) { index, id in
                if let instance = model.instance(id: id) {
                    row(instance, isLast: index == order.count - 1, ids: ids)
                }
            }
        }
        .coordinateSpace(.named(Self.space))
        .animation(.snappy(duration: 0.2), value: order)
        // The form keeps the same inset above and below its row as at the sides. Each
        // row also has room above and below its icon, so take that back at the ends:
        // the first and last icons then sit as far from the card's edge as at the sides.
        .padding(.vertical, -Self.iconMargin)
    }

    /// The room a row keeps above and below its icon.
    private static let iconMargin = (rowHeight - SidebarIcon.Size.row.side) / 2

    /// The order on screen: the saved one, with the dragged row at the place it would drop.
    private func displayedOrder(_ ids: [String]) -> [String] {
        guard let drag else { return ids }
        return MenuBarOrder.moving(drag.id, to: dropIndex(drag, count: ids.count), in: ids)
    }

    private func dropIndex(_ drag: Drag, count: Int) -> Int {
        MenuBarOrder.dropIndex(
            from: drag.start, offset: drag.offset, rowHeight: Self.rowHeight, count: count)
    }

    private func row(_ instance: MenuBarInstance, isLast: Bool, ids: [String]) -> some View {
        let isDragged = drag?.id == instance.id
        let isModuleOn = instance.feature.map { model.isModuleEnabled($0.featureID) } ?? true
        return MenuBarOrderRow(
            instance: instance, style: model.options(instanceID: instance.id)?.style,
            spacerWidth: model.spacerWidth(id: instance.id), isModuleOn: isModuleOn
        )
        .frame(height: Self.rowHeight)
        .overlay(alignment: .bottom) {
            if !isLast && !isDragged { Divider() }
        }
        .background {
            if isDragged {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .padding(.horizontal, -Self.liftInset)
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
            }
        }
        .offset(y: isDragged ? liftedOffset(ids: ids) : 0)
        .zIndex(isDragged ? 1 : 0)
        // The dragged row tracks the pointer exactly; only the others animate.
        .transaction { if isDragged { $0.animation = nil } }
        .contentShape(.rect)
        // Set on every pointer move rather than pushed and popped, so the cursor can't
        // get stuck when a drag ends over another row.
        .onContinuousHover { phase in
            switch phase {
            case .active: (drag == nil ? NSCursor.openHand : NSCursor.closedHand).set()
            case .ended: if drag == nil { NSCursor.arrow.set() }
            }
        }
        .gesture(dragGesture(instance.id, ids: ids))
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

    /// The dragged row's offset from its place in the displayed order, so it stays under
    /// the pointer while the order changes beneath it.
    private func liftedOffset(ids: [String]) -> CGFloat {
        guard let drag else { return 0 }
        let shift = CGFloat(dropIndex(drag, count: ids.count) - drag.start) * Self.rowHeight
        return drag.offset - shift
    }

    private func dragGesture(_ id: String, ids: [String]) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if drag == nil, let start = ids.firstIndex(of: id) {
                    drag = Drag(id: id, start: start, offset: 0)
                }
                NSCursor.closedHand.set()
                drag?.offset = value.translation.height
            }
            .onEnded { _ in
                guard let finished = drag else { return }
                NSCursor.openHand.set()
                withAnimation(.snappy(duration: 0.2)) {
                    model.moveItem(finished.id, to: dropIndex(finished, count: ids.count))
                    drag = nil
                }
            }
    }

    private static let space = "menuBarOrder"
    /// Every row is the same height, so a drag distance maps straight to a place.
    private static let rowHeight: CGFloat = 36
    /// How far the lifted row's card reaches past the row's content on each side.
    private static let liftInset: CGFloat = 6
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
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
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
