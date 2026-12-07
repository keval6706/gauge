import SwiftUI

/// The macOS 14–15 Settings layout: the system split view with its flush sidebar and
/// toolbar title, and the page's groups as opaque cards on the window background.
///
/// It doesn't depend on the macOS version, so it can be previewed on any Mac.
struct ClassicSettingsLayout<Sidebar: View, Detail: View>: View {
    /// The sidebar column's narrowest and usual widths.
    static var sidebarMinWidth: CGFloat { 200 }
    static var sidebarIdealWidth: CGFloat { 215 }
    /// Space around the page's groups.
    static var contentMargins: EdgeInsets { EdgeInsets(top: 0, leading: 22, bottom: 22, trailing: 22) }

    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let detail: Detail

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: Self.sidebarMinWidth, ideal: Self.sidebarIdealWidth)
                // System Settings has no sidebar toggle; neither does this window.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .environment(\.settingsGroupAppearance, .classic)
                .environment(\.settingsPageMargins, Self.contentMargins)
        }
    }
}

#Preview("Classic layout") {
    ClassicSettingsLayout {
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
