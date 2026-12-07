import GaugeCore
import GaugeUI
import SwiftUI

/// The Settings window, laid out like macOS System Settings: a sidebar with General, one
/// row per menu bar item and About, and a grouped form for the selected page.
///
/// On macOS 26 and later the window is Liquid Glass with a floating glass sidebar panel
/// (`GlassSettingsLayout`); earlier versions get the classic flush sidebar of a
/// `NavigationSplitView`. The sidebar list takes keyboard focus when the window opens, so
/// its selection shows in the accent colour (an unfocused sidebar draws it in grey), and
/// gets it back when the app is reactivated if it had it before. A page is always selected.
struct SettingsView: View {
    /// A sidebar destination.
    enum Pane: Hashable {
        case general
        /// A menu bar item, by id.
        case item(String)
        case about
    }

    /// Extra inset of a sidebar section title, lining it up with the rows' icons.
    private static let sectionHeaderLeading: CGFloat = 4
    /// Moves a sidebar section title up, closer to the row above, as in the mockups.
    private static let sectionHeaderLift: CGFloat = -3

    let model: SettingsModel
    @State private var selection: Pane = .general
    @FocusState private var isSidebarFocused: Bool
    /// Whether the sidebar had keyboard focus when the app was last deactivated.
    @State private var sidebarHadFocus = true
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
                ClassicSettingsLayout(title: pageTitle) {
                    sidebar
                } detail: {
                    detail
                }
            }
        }
        .background(SettingsWindowTracker())
        .frame(minWidth: 680, minHeight: 460)
    }

    private var sidebar: some View {
        List(selection: sidebarSelection) {
            row("General", symbolName: "gearshape", tint: .gray)
                .tag(Pane.general)
            Section {
                ForEach(model.entries) { entry in
                    itemRow(entry.item)
                        .tag(Pane.item(entry.id))
                }
            } header: {
                sectionHeader("Menu Bar Items")
            }
            Section {
                row("About", symbolName: "info.circle", tint: .gray)
                    .tag(Pane.about)
            } header: {
                sectionHeader("Gauge")
            }
        }
        .listStyle(.sidebar)
        .focused($isSidebarFocused)
        .onAppear { isSidebarFocused = true }
        // The list loses focus when the app is deactivated. Take it back on return so the
        // selection doesn't turn grey, but only if it had it: someone who tabbed to a
        // control keeps their place.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
            sidebarHadFocus = isSidebarFocused
        }
        .onChange(of: appearsActive) { _, isActive in
            if isActive && sidebarHadFocus { isSidebarFocused = true }
        }
    }

    /// The list's selection. ⌘-clicking the selected row asks to clear it; that is ignored,
    /// so the sidebar always shows which page is open.
    private var sidebarSelection: Binding<Pane?> {
        Binding(
            get: { selection },
            set: { newValue in
                if let newValue { selection = newValue }
            })
    }

    /// The selected page's title: shown at the top of the content in both layouts and,
    /// through each page's `navigationTitle`, as the (hidden) window title.
    private var pageTitle: Text {
        switch selection {
        case .item(let id):
            model.entry(id: id).map { Text($0.item.title) } ?? Text(verbatim: "")
        case .about:
            Text("About")
        case .general:
            Text("General")
        }
    }

    /// A sidebar section title, aligned with the rows' icons as in System Settings.
    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .foregroundStyle(.secondary)
            .padding(.leading, Self.sectionHeaderLeading)
            .padding(.top, Self.sectionHeaderLift)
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
                    .font(.subheadline)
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
        case .general:
            GeneralSettingsPane(model: model)
                .navigationTitle("General")
        }
    }
}
