import SwiftUI

/// The selected page's bold title at the top of the Settings content, as in System
/// Settings. Both window layouts draw it and hide the toolbar's title, so it appears once.
struct SettingsPageTitle: View {
    /// Space between the title and the first group.
    static var bottomSpacing: CGFloat { 16 }

    let title: Text

    var body: some View {
        title
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.primary)
            // Near-black like the rows, not the window material's vibrant tone.
            .environment(\.backgroundMaterial, nil)
            .padding(.bottom, Self.bottomSpacing)
            .accessibilityAddTraits(.isHeader)
    }
}
