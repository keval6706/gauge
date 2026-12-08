import GaugeCore
import GaugeUI
import SwiftUI

/// The Settings window, laid out like System Settings and drawn by macOS: a
/// `NavigationSplitView` whose sidebar lists General, one row per menu bar item and
/// About, and the selected page as a grouped `Form`.
///
/// The window, the sidebar, its selection and the toolbar are the system's own on every
/// supported macOS; this view draws none of them. The sidebar list takes keyboard focus
/// when the window opens, and gets it back when the app is reactivated if it had it
/// before. A page is always selected.
struct SettingsView: View {
    /// A sidebar destination.
    enum Pane: Hashable {
        case general
        /// A menu bar item, by id.
        case item(String)
        /// A feature's own page, for features whose items have none.
        case featurePage(FeatureID)
        case about
    }

    /// The sidebar's fixed width, as in System Settings.
    private static let sidebarWidth: CGFloat = 214
    /// The content's size, below the toolbar: with the 52 pt unified toolbar the window is
    /// 780 × 566. It is fixed, so zoom stays dimmed as in System Settings.
    private static let windowSize = CGSize(width: 780, height: 514)

    let model: SettingsModel
    @State private var selection: Pane = .general
    @FocusState private var isSidebarFocused: Bool
    /// Whether the sidebar had keyboard focus when the app was last deactivated.
    @State private var sidebarHadFocus = true
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(
                    min: Self.sidebarWidth, ideal: Self.sidebarWidth, max: Self.sidebarWidth
                )
                // System Settings has no sidebar toggle; neither does this window.
                .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                // A line always divides the toolbar from the page. macOS draws one only
                // once the page scrolls under the toolbar; this one sits in the same place.
                // Below it the grouped form keeps 20 pt above the first card, the same as
                // its side margins.
                .overlay(alignment: .top) { Divider() }
        }
        .overlay(alignment: .topLeading) {
            SettingsWindowTracker()
                .frame(width: 0, height: 0)
        }
        .frame(width: Self.windowSize.width, height: Self.windowSize.height)
    }

    private var sidebar: some View {
        List(selection: sidebarSelection) {
            row(.general)
                .tag(Pane.general)
            Section("Menu Bar Items") {
                ForEach(model.entries.filter(\.item.hasSettingsPage)) { entry in
                    row(.item(entry.item))
                        .badge(model.isEnabled(entry.item) ? nil : Text("Off"))
                        .tag(Pane.item(entry.id))
                }
                ForEach(model.featurePages, id: \.feature.featureID) { feature, page in
                    row(.page(page))
                        .tag(Pane.featurePage(feature.featureID))
                }
            }
            Section("Gauge") {
                row(.about)
                    .tag(Pane.about)
            }
        }
        .listStyle(.sidebar)
        .focused($isSidebarFocused)
        .onAppear { isSidebarFocused = true }
        // The list loses focus when the app is deactivated. Take it back on return, but
        // only if it had it: someone who tabbed to a control keeps their place.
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

    private func row(_ page: SettingsPageAppearance) -> some View {
        Label {
            page.title
        } icon: {
            SidebarIcon(symbolName: page.symbolName, tint: page.tint)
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
        case .featurePage(let id):
            if let page = model.featurePages.first(where: { $0.feature.featureID == id })?.page {
                Form {
                    Section {
                        SettingsPageHeader(appearance: .page(page))
                    }
                    page.content
                }
                .formStyle(.grouped)
                .navigationTitle(Text(page.title))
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
