import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// A module's Menu Bar Items: the "Shown" strip of its instances in the menu bar, live and in
/// menu bar order, and the "Available" strip with every style each of its items can take,
/// then a spacer.
///
/// Click a style in Available to add it to the end of Shown, or drag it to a place in Shown
/// (a style can be added more than once). Hover a Shown tile and click its × to remove it,
/// press Delete while it has focus, or drag it back to Available, which turns into a remove
/// target during the drag. Drag within Shown to reorder: tiles follow the pointer and the
/// Shown tiles make room where the dragged one will land, as in Menu Bar Order. Click a Shown
/// tile for its options. VoiceOver gets Add, Remove, Move Left and Move Right actions.
///
/// The editor tracks every drag itself (``MenuBarItemsDrag``): a gesture on the dragged tile
/// would be cancelled when the tile is hidden from Shown, leaving the drag stuck.
struct MenuBarItemsEditor: View {
    let model: SettingsModel
    let module: SettingsModel.Module

    /// What is being dragged.
    enum Payload: Equatable {
        case instance(String)
        case style(templateID: String, style: MenuBarStyle)
        case spacer
    }

    /// A drag in progress: what, where the pointer is, the tile's size, and the Shown tiles'
    /// frames when it began, so the drop place doesn't shift as the tiles make room.
    struct Drag {
        let payload: Payload
        var location: CGPoint
        let size: CGSize
        let shownFrames: [(id: String, frame: CGRect)]
    }

    @State var drag: Drag?
    /// True while the editor's drag gesture is active; it resets even when the system cancels
    /// the gesture without ending it, which clears a drag left behind.
    @GestureState var isGestureActive = false
    @State var shownFrames: [String: CGRect] = [:]
    @State var availableFrames: [String: CGRect] = [:]
    @State var shownStripFrame: CGRect = .zero
    /// The Shown tile whose options popover is open.
    @State var selectedID: String?
    /// The tile under the pointer, which shows its × (Shown) or + (Available).
    @State var hoveredKey: String?
    @FocusState private var focusedID: String?

    nonisolated static let space = "menuBarItemsEditor"
    static let tileHeight: CGFloat = 32
    static let tilePadding: CGFloat = 10
    private static let tileSpacing: CGFloat = 8
    /// How far outside the Shown strip a drop still counts as on it.
    static let dropSlop: CGFloat = 10

    var strip: [MenuBarInstance] { model.strip(of: module) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            stripTitle(Text("Shown"))
            shownStrip
            stripTitle(Text("Available"))
                .padding(.top, 4)
            availableStrips
                .overlay { removeZone }
        }
        .padding(.vertical, 6)
        .coordinateSpace(.named(Self.space))
        .simultaneousGesture(dragGesture)
        .onChange(of: isGestureActive) { _, isActive in
            if !isActive, drag != nil { endDrag() }
        }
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
                Text("Click a style below to show it in the menu bar.")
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
        let key = shownKey(instance.id)
        let showsRemove = drag == nil && (hoveredKey == key || focusedID == instance.id)
        return tile(for: instance)
            .onGeometryChange(
                for: CGRect.self, of: { $0.frame(in: .named(Self.space)) },
                action: {
                    shownFrames[instance.id] = $0
                }
            )
            .contentShape(.rect)
            .onTapGesture { selectedID = instance.id }
            // Inside the hover area, so moving onto the × keeps it shown.
            .overlay(alignment: .topLeading) {
                if showsRemove { removeButton(instance) }
            }
            .onContinuousHover { phase in
                hover(phase, key: key)
                updateCursor(phase)
            }
            .focusable()
            .focused($focusedID, equals: instance.id)
            // No focus ring: clicking or dragging a tile focuses it, and the ring then
            // outlined it. The × shows while it has focus instead.
            .focusEffectDisabled()
            .onDeleteCommand { remove(instance.id) }
            .popover(isPresented: popoverBinding(instance.id), arrowEdge: .bottom) {
                InstanceOptionsView(model: model, instanceID: instance.id)
            }
            .contextMenu {
                Button("Options…") { selectedID = instance.id }
                Button("Remove") { remove(instance.id) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label(for: instance))
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("Shows its options."))
            .accessibilityAction { selectedID = instance.id }
            .accessibilityActions {
                Button("Remove") { remove(instance.id) }
                if index > 0 {
                    Button("Move Left") { model.moveInstance(instance.id, to: index - 1, in: module) }
                }
                if index < strip.count - 1 {
                    Button("Move Right") { model.moveInstance(instance.id, to: index + 1, in: module) }
                }
            }
    }

    /// The small × on a hovered or focused Shown tile. VoiceOver uses the tile's Remove action.
    private func removeButton(_ instance: MenuBarInstance) -> some View {
        Button {
            remove(instance.id)
        } label: {
            TileBadge(systemName: "xmark", fill: .secondary)
        }
        .buttonStyle(.plain)
        .offset(x: -TileBadge.size / 2.5, y: -TileBadge.size / 2.5)
        .help(Text("Remove"))
        .accessibilityHidden(true)
    }

    func remove(_ id: String) {
        if selectedID == id { selectedID = nil }
        if hoveredKey == shownKey(id) { hoveredKey = nil }
        withAnimation(.snappy(duration: 0.2)) { model.removeInstance(id) }
    }

    func shownKey(_ id: String) -> String { "shown:\(id)" }

    private func hover(_ phase: HoverPhase, key: String) {
        switch phase {
        case .active: hoveredKey = key
        case .ended: if hoveredKey == key { hoveredKey = nil }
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
        let isShown = isInShown(payload)
        let showsAdd = drag == nil && hoveredKey == key
        return VStack(alignment: .leading, spacing: 4) {
            previewTile(payload, entry: entry)
                .overlay(alignment: .topTrailing) {
                    if showsAdd { TileBadge(systemName: "plus", fill: .accentColor).allowsHitTesting(false) }
                }
            HStack(spacing: 3) {
                if isShown {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.green)
                }
                name
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .onGeometryChange(
            for: CGRect.self, of: { $0.frame(in: .named(Self.space)) }, action: { availableFrames[key] = $0 }
        )
        .contentShape(.rect)
        .onTapGesture { add(payload, at: .max) }
        .onContinuousHover { phase in
            hover(phase, key: key)
            updateCursor(phase)
        }
        .help(Text("Click to add it to the menu bar, or drag it to a place in Shown."))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.map { Text("\(Text($0.item.title)), \(name)") } ?? name)
        .accessibilityValue(isShown ? Text("In the menu bar") : Text(verbatim: ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Adds it to the menu bar."))
        .accessibilityAction { add(payload, at: .max) }
        .accessibilityActions {
            Button("Add") { add(payload, at: .max) }
        }
    }

    /// Whether a copy of this style is in Shown (a spacer never counts).
    private func isInShown(_ payload: Payload) -> Bool {
        guard case .style(let templateID, let style) = payload else { return false }
        return strip.contains { instance in
            instance.templateID == templateID && model.options(instanceID: instance.id)?.style == style
        }
    }

    /// Every Available tile's payload, by its key.
    var availablePayloads: [String: Payload] {
        var payloads = [availableKey(.spacer): Payload.spacer]
        for entry in module.templates {
            for style in entry.item.supportedStyles {
                let payload = Payload.style(templateID: entry.id, style: style)
                payloads[availableKey(payload)] = payload
            }
        }
        return payloads
    }

    func availableKey(_ payload: Payload) -> String {
        switch payload {
        case .instance(let id): id
        case .style(let templateID, let style): "\(templateID).\(style.rawValue)"
        case .spacer: MenuBarInstanceID.spacerTemplateID
        }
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
