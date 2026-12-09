import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// A module's Menu Bar Items: the "Shown" strip of its instances in the menu bar, live and in
/// menu bar order, and the "Available" strip with every style each of its items can take,
/// then a spacer.
///
/// Drag a tile from Available to Shown to add it (a style can be added more than once), drag
/// within Shown to reorder, and drag out of Shown to remove. Tiles follow the pointer and the
/// Shown tiles make room where the dragged one will land, as in Menu Bar Order. Click a Shown
/// tile for its options. VoiceOver gets Add, Remove, Move Left and Move Right actions.
struct MenuBarItemsEditor: View {
    let model: SettingsModel
    let module: SettingsModel.Module

    /// What is being dragged.
    private enum Payload: Equatable {
        case instance(String)
        case style(templateID: String, style: MenuBarStyle)
        case spacer
    }

    /// A drag in progress: what, where the pointer is, the tile's size, and the Shown tiles'
    /// frames when it began, so the drop place doesn't shift as the tiles make room.
    private struct Drag {
        let payload: Payload
        var location: CGPoint
        let size: CGSize
        let shownFrames: [(id: String, frame: CGRect)]
    }

    @State private var drag: Drag?
    @State private var shownFrames: [String: CGRect] = [:]
    @State private var availableFrames: [String: CGRect] = [:]
    @State private var shownStripFrame: CGRect = .zero
    /// The Shown tile whose options popover is open.
    @State private var selectedID: String?

    private nonisolated static let space = "menuBarItemsEditor"
    static let tileHeight: CGFloat = 32
    private static let tilePadding: CGFloat = 10
    private static let tileSpacing: CGFloat = 8
    /// How far outside the Shown strip a drop still counts as on it.
    private static let dropSlop: CGFloat = 10

    private var strip: [MenuBarInstance] { model.strip(of: module) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            stripTitle(Text("Shown"))
            shownStrip
            stripTitle(Text("Available"))
                .padding(.top, 4)
            availableStrips
        }
        .padding(.vertical, 6)
        .coordinateSpace(.named(Self.space))
        .overlay(alignment: .topLeading) { floatingTile }
        .opacity(model.isModuleEnabled(module.id) ? 1 : Self.offOpacity)
    }

    private static let offOpacity = 0.6

    private func stripTitle(_ title: Text) -> some View {
        title
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Shown

    /// The Shown tiles as they appear: without the dragged one, and with a gap where it would land.
    private var slots: [ShownSlot] {
        let dragged: String? = if case .instance(let id) = drag?.payload { id } else { nil }
        var slots = strip.filter { $0.id != dragged }.map { ShownSlot(id: $0.id, content: .instance($0)) }
        if let drag, isOverShown(drag.location) {
            slots.insert(ShownSlot(id: "gap", content: .gap(drag.size)), at: min(dropIndex(drag), slots.count))
        }
        return slots
    }

    private var shownStrip: some View {
        let isTarget = drag.map { isOverShown($0.location) } ?? false
        return FlowLayout(spacing: Self.tileSpacing, lineSpacing: Self.tileSpacing) {
            ForEach(slots) { slot in
                switch slot.content {
                case .instance(let instance):
                    shownTile(instance)
                case .gap(let size):
                    RoundedRectangle(cornerRadius: MenuBarPreview.cornerRadius, style: .continuous)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: size.width, height: size.height)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.tileHeight, alignment: .leading)
        .padding(Self.tileSpacing)
        .background {
            RoundedRectangle(cornerRadius: MenuBarPreview.cornerRadius + 2, style: .continuous)
                .strokeBorder(
                    isTarget ? Color.accentColor : Color.secondary.opacity(0.35),
                    style: StrokeStyle(lineWidth: 1, dash: strip.isEmpty ? [4, 3] : []))
        }
        .overlay {
            if strip.isEmpty && drag == nil {
                Text("Drag a style here to show it in the menu bar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(Self.space)) }, action: { shownStripFrame = $0 })
        .animation(.snappy(duration: 0.2), value: slots.map(\.id))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Shown"))
    }

    private func shownTile(_ instance: MenuBarInstance) -> some View {
        let index = strip.firstIndex { $0.id == instance.id } ?? 0
        return tile(for: instance)
            .onGeometryChange(
                for: CGRect.self, of: { $0.frame(in: .named(Self.space)) },
                action: {
                    shownFrames[instance.id] = $0
                }
            )
            .contentShape(.rect)
            .onTapGesture { selectedID = instance.id }
            .gesture(dragGesture(.instance(instance.id), frame: shownFrames[instance.id]))
            .onContinuousHover(perform: updateCursor)
            .popover(isPresented: popoverBinding(instance.id), arrowEdge: .bottom) {
                InstanceOptionsView(model: model, instanceID: instance.id)
            }
            .contextMenu {
                Button("Options…") { selectedID = instance.id }
                Button("Remove") { model.removeInstance(instance.id) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label(for: instance))
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("Shows its options."))
            .accessibilityAction { selectedID = instance.id }
            .accessibilityActions {
                Button("Remove") { model.removeInstance(instance.id) }
                if index > 0 {
                    Button("Move Left") { model.moveInstance(instance.id, to: index - 1, in: module) }
                }
                if index < strip.count - 1 {
                    Button("Move Right") { model.moveInstance(instance.id, to: index + 1, in: module) }
                }
            }
    }

    private func popoverBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { selectedID == id && drag == nil },
            set: { if !$0, selectedID == id { selectedID = nil } })
    }

    /// "CPU, Graph", or "Spacer".
    private func label(for instance: MenuBarInstance) -> Text {
        guard let item = instance.item, let options = model.options(instanceID: instance.id) else {
            return Text("Spacer")
        }
        return Text("\(Text(item.title)), \(Text(options.style.displayName))")
    }
}

extension MenuBarItemsEditor {
    // MARK: - Available

    private var availableStrips: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(module.templates) { entry in
                if module.templates.count > 1 {
                    Text(entry.item.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                FlowLayout(spacing: Self.tileSpacing, lineSpacing: Self.tileSpacing) {
                    ForEach(entry.item.supportedStyles) { style in
                        availableTile(.style(templateID: entry.id, style: style), entry: entry) {
                            Text(style.displayName)
                        }
                    }
                }
            }
            FlowLayout(spacing: Self.tileSpacing) {
                availableTile(.spacer, entry: nil) { Text("Spacer") }
            }
        }
    }

    private func availableTile(_ payload: Payload, entry: SettingsModel.Entry?, name: () -> Text) -> some View {
        let key = availableKey(payload)
        let name = name()
        return VStack(spacing: 4) {
            previewTile(payload, entry: entry)
            name
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .onGeometryChange(
            for: CGRect.self, of: { $0.frame(in: .named(Self.space)) }, action: { availableFrames[key] = $0 }
        )
        .contentShape(.rect)
        .gesture(dragGesture(payload, frame: availableFrames[key]))
        .onContinuousHover(perform: updateCursor)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.map { Text("\(Text($0.item.title)), \(name)") } ?? name)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Adds it to the menu bar."))
        .accessibilityAction { add(payload, at: .max) }
        .accessibilityActions {
            Button("Add") { add(payload, at: .max) }
        }
    }

    private func availableKey(_ payload: Payload) -> String {
        switch payload {
        case .instance(let id): id
        case .style(let templateID, let style): "\(templateID).\(style.rawValue)"
        case .spacer: MenuBarInstanceID.spacerTemplateID
        }
    }

    // MARK: - Tiles

    /// A Shown instance, live in its own options.
    @ViewBuilder private func tile(for instance: MenuBarInstance) -> some View {
        if let item = instance.item, let options = model.options(instanceID: instance.id) {
            labelTile(item: item, options: options)
        } else {
            spacerTile(width: model.spacerWidth(id: instance.id))
        }
    }

    /// What an Available tile adds: the item in that style with the default options.
    @ViewBuilder private func previewTile(_ payload: Payload, entry: SettingsModel.Entry?) -> some View {
        switch payload {
        case .style(_, let style):
            if let item = entry?.item {
                labelTile(item: item, options: newInstanceOptions(item, style: style))
            }
        case .spacer:
            spacerTile(width: .regular)
        case .instance(let id):
            if let instance = model.instance(id: id) { tile(for: instance) }
        }
    }

    /// A new instance's options in `style`: no value, the standard look, the shared warning.
    private func newInstanceOptions(_ item: MenuBarItem, style: MenuBarStyle) -> MenuBarOptions {
        var options = model.options(item)
        options.style = style
        options.showValue = false
        options.appearance = .standard
        return options
    }

    private func labelTile(item: MenuBarItem, options: MenuBarOptions) -> some View {
        LiveMenuBarLabel(item: item, options: options)
            .fixedSize()
            .font(.system(size: MenuBarPreview.fontSize))
            .padding(.horizontal, Self.tilePadding)
            .frame(height: Self.tileHeight)
            .menuBarSurface()
    }

    private func spacerTile(width: MenuBarSpacerWidth) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            .frame(width: width.points, height: Self.tileHeight / 2)
            .padding(.horizontal, Self.tilePadding)
            .frame(height: Self.tileHeight)
            .menuBarSurface()
    }

    @ViewBuilder private var floatingTile: some View {
        if let drag {
            previewTile(drag.payload, entry: draggedEntry(drag.payload))
                .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
                .position(drag.location)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func draggedEntry(_ payload: Payload) -> SettingsModel.Entry? {
        guard case .style(let templateID, _) = payload else { return nil }
        return module.templates.first { $0.id == templateID }
    }

    // MARK: - Dragging

    private func isOverShown(_ location: CGPoint) -> Bool {
        shownStripFrame.insetBy(dx: -Self.dropSlop, dy: -Self.dropSlop).contains(location)
    }

    private func dropIndex(_ drag: Drag) -> Int {
        StripDrop.index(at: drag.location, frames: drag.shownFrames.map(\.frame))
    }

    private func dragGesture(_ payload: Payload, frame: CGRect?) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if drag == nil {
                    selectedID = nil
                    let dragged: String? = if case .instance(let id) = payload { id } else { nil }
                    let others = strip.map(\.id).filter { $0 != dragged }
                    drag = Drag(
                        payload: payload, location: value.location,
                        size: frame?.size ?? CGSize(width: 60, height: Self.tileHeight),
                        shownFrames: others.compactMap { id in shownFrames[id].map { (id, $0) } })
                }
                NSCursor.closedHand.set()
                drag?.location = value.location
            }
            .onEnded { value in
                guard var finished = drag else { return }
                finished.location = value.location
                NSCursor.openHand.set()
                withAnimation(.snappy(duration: 0.2)) {
                    drop(finished)
                    drag = nil
                }
            }
    }

    private func drop(_ drag: Drag) {
        guard isOverShown(drag.location) else {
            if case .instance(let id) = drag.payload { model.removeInstance(id) }
            return
        }
        let index = dropIndex(drag)
        switch drag.payload {
        case .instance(let id): model.moveInstance(id, to: index, in: module)
        default: add(drag.payload, at: index)
        }
    }

    private func add(_ payload: Payload, at index: Int) {
        switch payload {
        case .style(let templateID, let style):
            guard let item = module.templates.first(where: { $0.id == templateID })?.item else { return }
            model.addInstance(of: item, style: style, at: index, in: module)
        case .spacer:
            model.addSpacer(at: index, in: module)
        case .instance:
            break
        }
    }

    private func updateCursor(_ phase: HoverPhase) {
        switch phase {
        case .active: (drag == nil ? NSCursor.openHand : NSCursor.closedHand).set()
        case .ended: if drag == nil { NSCursor.arrow.set() }
        }
    }
}

/// One place in the Shown strip: an instance, or the gap where the dragged tile will land.
private struct ShownSlot: Identifiable {
    enum Content {
        case instance(MenuBarInstance)
        case gap(CGSize)
    }

    let id: String
    let content: Content
}
