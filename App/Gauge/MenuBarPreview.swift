import GaugeUI
import SwiftUI

/// A miniature menu bar showing one item, live, in the options the user has chosen,
/// followed by dimmed stand-ins for the system's own items.
struct MenuBarPreview: View {
    /// Space above the strip, from the top of the Menu Bar Style group.
    static let topMargin: CGFloat = 14
    /// Space left and right of the strip, from the sides of the Menu Bar Style group.
    static let horizontalMargin: CGFloat = 14
    /// Height of the strip, the height of a menu bar without a notch.
    static let height: CGFloat = 24
    /// Corner radius of the strip and of the style tiles.
    static let cornerRadius: CGFloat = 7
    /// Point size of menu bar text and symbols, in the strip and the style tiles.
    static let fontSize: CGFloat = 13
    /// Space between the strip's edges and its first and last items.
    private static let contentPadding: CGFloat = 10
    /// Space between items in the strip.
    private static let itemSpacing: CGFloat = 12
    /// Generic system items shown dimmed to the right of the previewed item.
    private static let neighbourSymbols = ["wifi", "magnifyingglass", "switch.2"]

    let item: MenuBarItem
    let options: MenuBarOptions

    var body: some View {
        HStack(spacing: Self.itemSpacing) {
            Spacer(minLength: 0)
            LiveMenuBarLabel(item: item, options: options)
                .fixedSize()
            ForEach(Self.neighbourSymbols, id: \.self) { symbol in
                Image(systemName: symbol)
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: Self.fontSize))
        .padding(.horizontal, Self.contentPadding)
        .frame(height: Self.height)
        .menuBarSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Menu bar preview"))
        .accessibilityValue(Text(options.style.displayName))
    }
}

extension View {
    /// A rounded stand-in for the menu bar behind a label: a semantic fill that stays
    /// visible on a Settings group in light and dark mode.
    func menuBarSurface() -> some View {
        background(
            .fill.tertiary,
            in: RoundedRectangle(cornerRadius: MenuBarPreview.cornerRadius, style: .continuous))
    }
}
