import AppKit
import SwiftUI

/// Sizes shared by the menu bar previews in Settings.
enum MenuBarPreview {
    /// Corner radius of the preview tiles.
    static let cornerRadius: CGFloat = 7
    /// Point size of menu bar text and symbols in the previews: the system menu bar font's size.
    static var fontSize: CGFloat { NSFont.menuBarFont(ofSize: 0).pointSize }
}

extension View {
    /// A rounded stand-in for the menu bar behind a label: a semantic fill that stays
    /// visible in a grouped form in light and dark mode.
    func menuBarSurface() -> some View {
        background(
            .fill.tertiary,
            in: RoundedRectangle(cornerRadius: MenuBarPreview.cornerRadius, style: .continuous))
    }
}
