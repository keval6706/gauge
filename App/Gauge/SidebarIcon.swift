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

        var symbolSize: CGFloat {
            switch self {
            case .row: 12
            case .header: 27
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
                    .font(.system(size: size.symbolSize, weight: .medium))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}
