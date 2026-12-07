import GaugeCore
import GaugeUI
import SwiftUI

/// One picture tile per menu bar style, each showing the item's real label in that style,
/// with the selected tile ringed in the accent colour, like the Appearance picker in
/// System Settings.
struct StylePicker: View {
    /// Space between the preview strip and the tiles.
    static let topSpacing: CGFloat = 16
    /// Space left and right of the tile row, from the sides of the Menu Bar Style group.
    static let horizontalMargin: CGFloat = 14
    /// Space below the tile row, before the group's next row.
    static let bottomMargin: CGFloat = 14
    private static let tileSpacing: CGFloat = 10
    private static let tileHeight: CGFloat = 40
    private static let ringWidth: CGFloat = 2.5
    private static let nameSpacing: CGFloat = 5
    private static let nameMinimumScale: CGFloat = 0.8

    let item: MenuBarItem
    let options: MenuBarOptions
    let select: (MenuBarStyle) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Self.tileSpacing) {
            ForEach(item.supportedStyles) { style in
                tile(for: style)
            }
        }
    }

    private func tile(for style: MenuBarStyle) -> some View {
        let isSelected = style == options.style
        let shape = RoundedRectangle(cornerRadius: MenuBarPreview.cornerRadius, style: .continuous)
        return Button {
            select(style)
        } label: {
            VStack(spacing: Self.nameSpacing) {
                LiveMenuBarLabel(item: item, options: tileOptions(style))
                    .fixedSize()
                    .font(.system(size: MenuBarPreview.fontSize))
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.tileHeight)
                    .menuBarSurface()
                    .overlay {
                        if isSelected {
                            shape.strokeBorder(Color.accentColor, lineWidth: Self.ringWidth)
                        }
                    }
                Text(style.displayName)
                    .font(.caption)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    // One line on every tile, shrinking slightly in a narrow window
                    // rather than wrapping or truncating.
                    .lineLimit(1)
                    .minimumScaleFactor(Self.nameMinimumScale)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(style.displayName))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// The user's options in `style`, without the optional value so each tile shows the
    /// style itself; the preview strip above shows the full result.
    private func tileOptions(_ style: MenuBarStyle) -> MenuBarOptions {
        var copy = options
        copy.style = style
        copy.showValue = false
        return copy
    }
}
