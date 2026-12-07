import GaugeCore
import GaugeUI
import SwiftUI

/// The Settings window, laid out like macOS System Settings: a sidebar of panes
/// with each feature's on/off switch, and a grouped form for the selected pane.
struct SettingsView: View {
    /// A sidebar destination.
    enum Pane: Hashable {
        case general
        case feature(FeatureID)
    }

    let model: SettingsModel
    @State private var selection: Pane? = .general

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Label("General", systemImage: "gearshape")
                    .tag(Pane.general)
                Section("Menu Bar") {
                    ForEach(model.features, id: \.featureID) { feature in
                        sidebarRow(for: feature)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 215)
            // System Settings has no sidebar toggle; neither does this window.
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
        }
        .background(SettingsWindowTracker())
        .navigationTitle("Gauge Settings")
        .frame(minWidth: 680, minHeight: 460)
    }

    private func sidebarRow(for feature: any Feature) -> some View {
        let type = type(of: feature)
        return HStack {
            Label {
                Text(type.displayName)
            } icon: {
                Image(systemName: type.symbolName)
            }
            Spacer()
            Toggle(
                isOn: Binding(
                    get: { model.isEnabled(feature) },
                    set: { model.setEnabled($0, feature) })
            ) {
                Text("Show \(Text(type.displayName)) in the menu bar")
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
        }
        .tag(Pane.feature(type.id))
    }

    @ViewBuilder private var detail: some View {
        switch selection {
        case .feature(let id):
            if let feature = model.features.first(where: { $0.featureID == id }) {
                FeatureSettingsPane(model: model, feature: feature)
            }
        case .general, nil:
            GeneralSettingsPane(model: model)
        }
    }
}

extension Feature {
    /// The conforming type's `id`, reachable from an existential.
    var featureID: FeatureID { Self.id }
}
