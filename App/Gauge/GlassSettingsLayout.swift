import SwiftUI

/// The macOS 26+ Settings layout: a Liquid Glass window with a floating glass sidebar
/// panel inset from the window edges, the traffic lights inside the panel, and a bold
/// page title at the top of the content, level with the traffic lights.
///
/// Built from public SwiftUI API (`glassEffect`, `containerBackground`) rather than the
/// system split view, whose sidebar is drawn flush with the window on macOS 27.
@available(macOS 26, *)
struct GlassSettingsLayout<Sidebar: View, Detail: View>: View {
    /// Space between the sidebar panel and the window's top, bottom and leading edges.
    static var sidebarInset: CGFloat { 8 }
    /// The sidebar panel's width.
    static var sidebarWidth: CGFloat { 210 }
    /// Space at the top of the panel for the traffic lights.
    static var sidebarTopPadding: CGFloat { 31 }
    /// Height of the band holding the page title; the title is centred in it, which puts
    /// it level with the traffic lights.
    static var headerHeight: CGFloat { 52 }
    /// The page title's leading edge, matching the grouped form's cards.
    static var titleLeading: CGFloat { 20 }

    let title: Text
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .scrollContentBackground(.hidden)
                .padding(.top, Self.sidebarTopPadding)
                // The panel and the content are their own surfaces under the hidden
                // toolbar: no title-bar fade over the first row or the first group.
                .scrollEdgeEffectHidden(true, for: .top)
                .frame(width: Self.sidebarWidth)
                // Concentric with the window's corners (HIG): the panel's radius is the
                // window's minus the inset (about 17 − 8 = 9 pt on macOS 27).
                .glassEffect(.regular, in: .rect(corners: .concentric, isUniform: true))
                .padding([.top, .bottom, .leading], Self.sidebarInset)
            VStack(alignment: .leading, spacing: 0) {
                title
                    .font(.title3.bold())
                    .padding(.leading, Self.titleLeading)
                    .frame(height: Self.headerHeight)
                    .accessibilityAddTraits(.isHeader)
                detail
                    .scrollContentBackground(.hidden)
                    .contentMargins(.top, SettingsView.formTopMargin, for: .scrollContent)
                    .scrollEdgeEffectHidden(true, for: .top)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .ignoresSafeArea()
        // The page title is drawn in the content; the toolbar shows neither it nor a
        // background, so nothing overlays the title or the first group.
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .containerBackground(.thinMaterial, for: .window)
    }
}
