import AppKit
import SwiftUI

/// Reports when the pointer enters or leaves the view, even while Gauge isn't the active
/// app. The dropdown can be open while another app stays frontmost, and SwiftUI's
/// `onHover` then reports nothing.
struct HoverTracker: NSViewRepresentable {
    /// Called with `true` on enter and `false` on exit.
    let onChange: @MainActor (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        TrackingView(onChange: onChange)
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.onChange = onChange
    }

    /// A view that only tracks the pointer; clicks pass through to the views above it.
    final class TrackingView: NSView {
        var onChange: @MainActor (Bool) -> Void

        init(onChange: @escaping @MainActor (Bool) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            for area in trackingAreas {
                removeTrackingArea(area)
            }
            addTrackingArea(
                NSTrackingArea(
                    rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        override func mouseEntered(with event: NSEvent) { onChange(true) }

        override func mouseExited(with event: NSEvent) { onChange(false) }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
