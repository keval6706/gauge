import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

extension MenuBarItemsEditor {
    // MARK: - Dragging

    func isOverShown(_ location: CGPoint) -> Bool {
        MenuBarItemsDrag.isOverShown(location, shownStrip: shownStripFrame, slop: Self.dropSlop)
    }

    func dropIndex(_ drag: Drag) -> Int {
        StripDrop.index(at: drag.location, frames: drag.shownFrames.map(\.frame))
    }

    /// One gesture for the whole editor. It picks up the tile under the point where the drag
    /// began, so it outlives the dragged Shown tile, which is hidden while it moves.
    var dragGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
            .updating($isGestureActive) { _, isActive, _ in isActive = true }
            .onChanged { value in
                if drag == nil {
                    guard let picked = pickUp(at: value.startLocation) else { return }
                    selectedID = nil
                    hoveredKey = nil
                    let dragged: String? = if case .instance(let id) = picked.payload { id } else { nil }
                    let others = strip.map(\.id).filter { $0 != dragged }
                    drag = Drag(
                        payload: picked.payload, location: value.location,
                        size: picked.frame.size,
                        shownFrames: others.compactMap { id in shownFrames[id].map { (id, $0) } })
                }
                NSCursor.closedHand.set()
                drag?.location = value.location
            }
            .onEnded { value in endDrag(at: value.location) }
    }

    /// The tile under `point` and its frame: a Shown tile first, then an Available one.
    func pickUp(at point: CGPoint) -> (payload: Payload, frame: CGRect)? {
        var tiles: [(key: String, frame: CGRect)] = strip.compactMap { instance in
            shownFrames[instance.id].map { (shownKey(instance.id), $0) }
        }
        let payloads = availablePayloads
        tiles += payloads.keys.sorted().compactMap { key in availableFrames[key].map { (key, $0) } }
        guard let key = MenuBarItemsDrag.tile(at: point, in: tiles),
            let frame = tiles.first(where: { $0.key == key })?.frame
        else { return nil }
        if key.hasPrefix("shown:") { return (.instance(String(key.dropFirst("shown:".count))), frame) }
        return payloads[key].map { ($0, frame) }
    }

    /// Lets go of the drag at `location`, or where the pointer last was when the gesture ended
    /// without reporting it (the system cancelled it). Whichever of the two runs first drops
    /// the tile; the other finds no drag left.
    func endDrag(at location: CGPoint? = nil) {
        guard var finished = drag else { return }
        NSCursor.arrow.set()
        if let location { finished.location = location }
        withAnimation(.snappy(duration: 0.2)) {
            drop(finished)
            drag = nil
        }
    }

    func drop(_ drag: Drag) {
        let kind: MenuBarItemsDrag.Kind = if case .instance = drag.payload { .shownItem } else { .availableStyle }
        let outcome = MenuBarItemsDrag.outcome(
            of: kind, at: drag.location, shownStrip: shownStripFrame, slop: Self.dropSlop,
            shownFrames: drag.shownFrames.map(\.frame))
        switch (outcome, drag.payload) {
        case (.move(let index), .instance(let id)): model.moveInstance(id, to: index, in: module)
        case (.remove, .instance(let id)): remove(id)
        case (.add(let index), _): add(drag.payload, at: index)
        default: break
        }
    }

    /// Over Available while a Shown tile is dragged: letting go there removes it.
    @ViewBuilder var removeZone: some View {
        if let drag, case .instance = drag.payload {
            let isTarget = !isOverShown(drag.location)
            RemoveDropZone(isTarget: isTarget)
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityHidden(true)
        }
    }

    func add(_ payload: Payload, at index: Int) {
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

    func updateCursor(_ phase: HoverPhase) {
        switch phase {
        case .active: (drag == nil ? NSCursor.openHand : NSCursor.closedHand).set()
        case .ended: if drag == nil { NSCursor.arrow.set() }
        }
    }
}
