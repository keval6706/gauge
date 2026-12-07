import GaugeCore
import GaugeUI
import SwiftUI

/// One picture tile per menu bar style, each showing the item's real label in that style,
/// with the selected tile ringed in the accent colour, like the Appearance picker in
/// System Settings.
struct StylePicker: View {
    /// Space between the preview strip and the tiles.
    static let topPadding: CGFloat = 16
    /// Space left and right of the tile row.
    static let horizontalPadding: CGFloat = 14
    /// Space below the tile row, before the group's next row.
    static let bottomPadding: CGFloat = 14
    private static let tileSpacing: CGFloat = 10
    private static let tileHeight: CGFloat = 40
    private static let tileCornerRadius: CGFloat = 7
    private static let ringWidth: CGFloat = 2.5
    private static let nameSpacing: CGFloat = 5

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
        let shape = RoundedRectangle(cornerRadius: Self.tileCornerRadius, style: .continuous)
        return Button {
            select(style)
        } label: {
            VStack(spacing: Self.nameSpacing) {
                LiveMenuBarLabel(item: item, options: tileOptions(style))
                    .fixedSize()
                    .font(.system(size: 13))
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.tileHeight)
                    .menuBarSurface(cornerRadius: Self.tileCornerRadius)
                    .overlay {
                        if isSelected {
                            shape.strokeBorder(Color.accentColor, lineWidth: Self.ringWidth)
                        }
                    }
                Text(style.displayName)
                    .font(.caption)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .multilineTextAlignment(.center)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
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
