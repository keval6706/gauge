import SwiftUI

/// The macOS 26+ Settings layout: a translucent window with a floating glass sidebar
/// panel inset from the window edges, the traffic lights inside the panel, a bold page
/// title at the top of the content and the page's groups as translucent glass cards.
///
/// Built from public SwiftUI API (`containerBackground` with a material, translucent
/// `settingsSurface` fills) rather than the system split view, whose sidebar is drawn
/// flush with the window on macOS 27. The window's material lets the desktop through, so
/// the desktop tints the panel and the cards as it does the mockup's frosted glass.
@available(macOS 26, *)
struct GlassSettingsLayout<Sidebar: View, Detail: View>: View {
    /// Space between the sidebar panel and the window's top, bottom and leading edges.
    static var sidebarInset: CGFloat { 8 }
    /// The sidebar panel's width.
    static var sidebarWidth: CGFloat { 210 }
    /// Space at the top of the panel for the traffic lights.
    static var sidebarTopPadding: CGFloat { 31 }
    /// Space above the page title, from the window's top edge.
    static var titleTop: CGFloat { 25 }
    /// Space between the page title and the first group.
    static var titleBottom: CGFloat { 16 }
    /// Space between the sidebar panel and the page's groups and title.
    static var contentLeading: CGFloat { 22 }
    /// Space between the page's groups and the window's trailing edge: the content
    /// margin plus the panel's inset, so the page sits evenly inside the window.
    static var contentTrailing: CGFloat { contentLeading + sidebarInset }
    /// Space below the last group when the page is scrolled to the end.
    static var contentBottom: CGFloat { 22 }

    let title: Text
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .scrollContentBackground(.hidden)
                // Labels in the primary colour on the light panel, not the window
                // material's vibrant tone.
                .environment(\.backgroundMaterial, nil)
                .padding(.top, Self.sidebarTopPadding)
                // The panel and the content are their own surfaces under the hidden
                // toolbar: no title-bar fade over the first row or the first group.
                .scrollEdgeEffectHidden(true, for: .top)
                .frame(width: Self.sidebarWidth)
                // Concentric with the window's corners (HIG): the panel's radius is the
                // window's minus the inset (about 17 − 8 = 9 pt on macOS 27).
                .settingsSurface(in: .rect(corners: .concentric, isUniform: true))
                .padding([.top, .bottom, .leading], Self.sidebarInset)
            VStack(alignment: .leading, spacing: 0) {
                title
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    // Near-black like the rows, not the window material's vibrant tone.
                    .environment(\.backgroundMaterial, nil)
                    .padding(.leading, Self.contentLeading)
                    .padding(.top, Self.titleTop)
                    .padding(.bottom, Self.titleBottom)
                    .accessibilityAddTraits(.isHeader)
                detail
                    .scrollEdgeEffectHidden(true, for: .top)
                    .environment(
                        \.settingsPageMargins,
                        EdgeInsets(
                            top: 0, leading: Self.contentLeading, bottom: Self.contentBottom,
                            trailing: Self.contentTrailing))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .environment(\.settingsGroupAppearance, .glass)
        .ignoresSafeArea()
        // The page title is drawn in the content; the toolbar shows neither it nor a
        // background, so nothing overlays the title or the first group.
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        // The desktop shows through the whole window, tinting the panel and the groups.
        .containerBackground(.ultraThinMaterial, for: .window)
    }
}
