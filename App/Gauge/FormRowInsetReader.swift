import AppKit
import SwiftUI

/// Measures how far a grouped `Form` row's content sits inside its group, so a row can
/// set its own margins exactly.
///
/// macOS ignores `.listRowInsets` in a grouped `Form` and pads every row by its own
/// amount (10 pt on macOS 27). A row that needs exact margins measures that padding
/// with this reader and adds only the difference. Put it in the row content's
/// `.background`: it reports the distance from the content's top and side edges to the
/// group that contains it, the nearest enclosing view with a different frame. When the
/// layout doesn't look like that (no such view, or uneven or implausible distances),
/// it reports `fallback`, the padding measured on macOS 27.
struct FormRowInsetReader: NSViewRepresentable {
    /// The row padding measured on macOS 27, used when nothing better can be measured.
    nonisolated static let fallback: CGFloat = 10
    /// Distances above this are not row padding: the group was misidentified.
    private nonisolated static let plausibleRange: ClosedRange<CGFloat> = 0...20

    let onChange: (CGFloat) -> Void

    func makeNSView(context: Context) -> ReaderView {
        ReaderView(onChange: onChange)
    }

    func updateNSView(_ nsView: ReaderView, context: Context) {
        nsView.onChange = onChange
    }

    /// The row padding for a content frame inside a group frame, both in window
    /// coordinates: the top and side distances when they agree and are plausible,
    /// otherwise `fallback`.
    nonisolated static func inset(content: CGRect, group: CGRect?) -> CGFloat {
        guard let group, group.contains(content) else { return fallback }
        let leading = content.minX - group.minX
        let trailing = group.maxX - content.maxX
        // AppKit window coordinates are flipped: the top edge is maxY.
        let top = group.maxY - content.maxY
        guard abs(leading - trailing) < 1, abs(leading - top) < 1, plausibleRange.contains(leading) else {
            return fallback
        }
        return leading
    }

    /// The AppKit side: measures after every layout and reports changes.
    final class ReaderView: NSView {
        var onChange: (CGFloat) -> Void
        private var reported: CGFloat?

        init(onChange: @escaping (CGFloat) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func layout() {
            super.layout()
            // Measured on the next turn of the run loop, when the enclosing group has its
            // final frame for this pass.
            DispatchQueue.main.async { [weak self] in self?.measure() }
        }

        private func measure() {
            guard window != nil else { return }
            let content = convert(bounds, to: nil)
            let inset = FormRowInsetReader.inset(content: content, group: groupFrame(around: content))
            guard inset != reported else { return }
            reported = inset
            onChange(inset)
        }

        /// The frame of the nearest ancestor that is not just a wrapper of this view.
        private func groupFrame(around content: CGRect) -> CGRect? {
            var ancestor = superview
            while let view = ancestor {
                let frame = view.convert(view.bounds, to: nil)
                if frame.integral != content.integral {
                    return frame
                }
                ancestor = view.superview
            }
            return nil
        }
    }
}
