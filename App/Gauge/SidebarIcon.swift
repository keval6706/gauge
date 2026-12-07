import SwiftUI

/// A white SF Symbol on a rounded square filled with a system colour, like the icons in
/// the System Settings sidebar and at the top of its pages.
struct SidebarIcon: View {
    /// The two sizes System Settings uses.
    enum Size {
        /// A sidebar row.
        case row
        /// The header card at the top of a settings page.
        case header

        var side: CGFloat {
            switch self {
            case .row: 20
            case .header: 46
            }
        }

        var cornerRadius: CGFloat {
            switch self {
            case .row: 6
            case .header: 12
            }
        }

        /// The square every symbol is fitted into, so wide symbols (a memory chip, a
        /// battery) and narrow ones (a thermometer) sit centred at the same visual size.
        /// `side - symbolBox` is even, so the margin is a whole point on each side and
        /// the symbol doesn't round half a pixel off centre on 1x displays.
        var symbolBox: CGFloat {
            switch self {
            case .row: 14
            case .header: 28
            }
        }
    }

    let symbolName: String
    let tint: Color
    var size: Size = .row

    var body: some View {
        RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
            .fill(tint.gradient)
            .frame(width: size.side, height: size.side)
            .overlay {
                Image(systemName: symbolName)
                    .resizable()
                    .fontWeight(.medium)
                    .scaledToFit()
                    .frame(width: size.symbolBox, height: size.symbolBox)
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}
