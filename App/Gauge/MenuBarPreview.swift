import GaugeUI
import SwiftUI

/// A miniature menu bar showing one item, live, in the options the user has chosen,
/// followed by dimmed stand-ins for the system's own items.
struct MenuBarPreview: View {
    /// Space above the strip, inside the Menu Bar Style group.
    static let topPadding: CGFloat = 14
    /// Space left and right of the strip, inside the Menu Bar Style group.
    static let horizontalPadding: CGFloat = 14
    /// Height of the strip, the height of a menu bar without a notch.
    static let height: CGFloat = 24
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
        .font(.system(size: 13))
        .padding(.horizontal, 10)
        .frame(height: Self.height)
        .menuBarSurface(cornerRadius: 7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Menu bar preview"))
        .accessibilityValue(Text(options.style.displayName))
    }
}

extension View {
    /// The menu bar's material, tinted just enough to stand out from a Settings group.
    func menuBarSurface(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background {
            shape.fill(.bar)
            shape.fill(.fill.quaternary)
        }
    }
}
