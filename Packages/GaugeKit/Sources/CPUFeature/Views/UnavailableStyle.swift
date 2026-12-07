import SwiftUI

extension View {
    /// Dims content that has no live value, the one "unavailable" rule shared by all CPU views.
    ///
    /// Graphs and meters stay in place (so the menu bar doesn't jump) but render in the
    /// secondary style, so stale history or an empty meter is never mistaken for live data.
    func dimmedWhenUnavailable(_ isUnavailable: Bool) -> some View {
        foregroundStyle(isUnavailable ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            .opacity(isUnavailable ? 0.4 : 1)
    }
}
