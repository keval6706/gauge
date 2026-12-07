import GaugeCore
import GaugeUI
import SwiftUI

/// The Settings window, laid out like macOS System Settings: a sidebar with General, one
/// row per menu bar item and About, and a grouped form for the selected page.
///
/// On macOS 26 and later the window is Liquid Glass with a floating glass sidebar panel
/// (`GlassSettingsLayout`); earlier versions get the classic flush sidebar of a
/// `NavigationSplitView`. The sidebar list takes keyboard focus when the window opens, so
/// its selection shows in the accent colour (an unfocused sidebar draws it in grey).
struct SettingsView: View {
    /// A sidebar destination.
    enum Pane: Hashable {
        case general
        /// A menu bar item, by id.
        case item(String)
        case about
    }

    /// Added to the grouped `Form`'s own top inset (20 pt on macOS 27), cancelling it so a
    /// page's first group starts about 24 pt below the page title, as in the mockups.
    static let formTopMargin: CGFloat = -20

    let model: SettingsModel
    @State private var selection: Pane? = .general
    @FocusState private var isSidebarFocused: Bool
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        Group {
            if #available(macOS 26, *) {
                GlassSettingsLayout(title: pageTitle) {
                    sidebar
                } detail: {
                    detail
                }
            } else {
                classicLayout
            }
        }
        .background(SettingsWindowTracker())
        .frame(minWidth: 680, minHeight: 460)
    }

    /// macOS 14–15: the system split view, its flush sidebar and its toolbar title.
    private var classicLayout: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 215)
                // System Settings has no sidebar toggle; neither does this window.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .contentMargins(.top, Self.formTopMargin, for: .scrollContent)
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            row("General", symbolName: "gearshape", tint: .gray)
                .tag(Pane.general)
            Section("Menu Bar Items") {
                ForEach(model.entries) { entry in
                    itemRow(entry.item)
                        .tag(Pane.item(entry.id))
                }
            }
            Section("Gauge") {
                row("About", symbolName: "info.circle", tint: .gray)
                    .tag(Pane.about)
            }
        }
        .listStyle(.sidebar)
        .focused($isSidebarFocused)
        .onAppear { isSidebarFocused = true }
        // The list loses focus when the app is deactivated; take it back on return so the
        // selection doesn't turn grey.
        .onChange(of: appearsActive) { _, isActive in
            if isActive { isSidebarFocused = true }
        }
    }

    /// The selected page's title: shown in the glass layout's header and, through each
    /// page's `navigationTitle`, as the window title.
    private var pageTitle: Text {
        switch selection {
        case .item(let id):
            model.entry(id: id).map { Text($0.item.title) } ?? Text(verbatim: "")
        case .about:
            Text("About")
        case .general, nil:
            Text("General")
        }
    }

    private func row(_ title: LocalizedStringKey, symbolName: String, tint: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            SidebarIcon(symbolName: symbolName, tint: tint)
        }
    }

    private func itemRow(_ item: MenuBarItem) -> some View {
        HStack {
            Label {
                Text(item.title)
            } icon: {
                SidebarIcon(symbolName: item.symbolName, tint: item.tint)
            }
            Spacer()
            if !model.isEnabled(item) {
                Text("Off")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var detail: some View {
        switch selection {
        case .item(let id):
            if let entry = model.entry(id: id) {
                ItemSettingsPane(model: model, entry: entry)
                    .navigationTitle(Text(entry.item.title))
                    // A fresh form per item, so one page's scroll position isn't reused.
                    .id(id)
            }
        case .about:
            AboutPane()
                .navigationTitle("About")
        case .general, nil:
            GeneralSettingsPane(model: model)
                .navigationTitle("General")
        }
    }
}
