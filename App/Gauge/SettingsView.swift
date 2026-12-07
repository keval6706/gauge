import GaugeCore
import GaugeUI
import SwiftUI

/// The Settings window, laid out like macOS System Settings: a sidebar with General, one
/// row per menu bar item and About, and a grouped form for the selected page.
///
/// The sidebar list takes keyboard focus when the window opens, so its selection shows in
/// the accent colour (an unfocused sidebar draws its selection in grey).
struct SettingsView: View {
    /// A sidebar destination.
    enum Pane: Hashable {
        case general
        /// A menu bar item, by id.
        case item(String)
        case about
    }

    let model: SettingsModel
    @State private var selection: Pane? = .general
    @FocusState private var isSidebarFocused: Bool

    var body: some View {
        NavigationSplitView {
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
            .focused($isSidebarFocused)
            .onAppear { isSidebarFocused = true }
            .navigationSplitViewColumnWidth(min: 200, ideal: 215)
            // System Settings has no sidebar toggle; neither does this window.
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
        }
        .background(SettingsWindowTracker())
        .frame(minWidth: 680, minHeight: 460)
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
