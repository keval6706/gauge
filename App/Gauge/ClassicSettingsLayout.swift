import SwiftUI

/// The macOS 14–15 Settings layout: the system split view with its flush sidebar, a bold
/// page title at the top of the content (in place of the toolbar's title) and the page's
/// groups as opaque cards on the window background.
///
/// It doesn't depend on the macOS version, so it can be previewed on any Mac.
struct ClassicSettingsLayout<Sidebar: View, Detail: View>: View {
    /// The sidebar column's narrowest and usual widths.
    static var sidebarMinWidth: CGFloat { 200 }
    static var sidebarIdealWidth: CGFloat { 215 }
    /// Space around the page's groups; the title above them has its own spacing.
    static var contentMargins: EdgeInsets { EdgeInsets(top: 0, leading: 22, bottom: 22, trailing: 22) }
    /// Space above the page title, from the window's top edge: the title sits in the
    /// toolbar's band, level with the traffic lights, as in System Settings.
    static var titleTop: CGFloat { 18 }

    let title: Text
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: Self.sidebarMinWidth, ideal: Self.sidebarIdealWidth)
                // System Settings has no sidebar toggle; neither does this window.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                SettingsPageTitle(title: title)
                    .padding(.leading, Self.contentMargins.leading)
                    .padding(.top, Self.titleTop)
                detail
                    .environment(\.settingsPageMargins, Self.contentMargins)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // The empty toolbar draws no band of its own; the title takes its place.
            .ignoresSafeArea(.container, edges: .top)
            .toolbarBackground(.hidden, for: .windowToolbar)
            .environment(\.settingsGroupAppearance, .classic)
        }
        .modifier(ToolbarTitleRemoved())
    }
}

/// Hides the toolbar's title, which the page title in the content replaces. The modifier
/// needs macOS 15; on macOS 14 `SettingsWindowTrackerView` hides the window title instead.
private struct ToolbarTitleRemoved: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}

#Preview("Classic layout") {
    ClassicSettingsLayout(title: Text(verbatim: "General")) {
        List {
            Label {
                Text(verbatim: "General")
            } icon: {
                SidebarIcon(symbolName: "gearshape", tint: .gray)
            }
        }
        .listStyle(.sidebar)
    } detail: {
        SettingsPage {
            SettingsGroup {
                LabeledContent {
                    Text(verbatim: "2 seconds")
                } label: {
                    Text(verbatim: "Update interval")
                }
            }
        }
        .navigationTitle(Text(verbatim: "General"))
    }
    .frame(width: 780, height: 540)
}
