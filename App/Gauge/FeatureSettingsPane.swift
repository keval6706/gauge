import GaugeCore
import GaugeUI
import SwiftUI

/// One feature's settings: which of its items are shown and how, then its own pane.
struct FeatureSettingsPane: View {
    let model: SettingsModel
    let feature: any Feature

    var body: some View {
        Form {
            Section("Menu Bar") {
                ForEach(feature.menuBarItems) { item in
                    Toggle(isOn: enabledBinding(item)) {
                        Text("Show \(Text(item.title)) in the menu bar")
                    }
                    Picker("Style", selection: styleBinding(item)) {
                        ForEach(item.supportedStyles) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .disabled(!model.isEnabled(item))
                }
            }
            if let settingsView = feature.settingsView {
                settingsView
            }
        }
        .formStyle(.grouped)
    }

    private func enabledBinding(_ item: MenuBarItem) -> Binding<Bool> {
        Binding(get: { model.isEnabled(item) }, set: { model.setEnabled($0, item) })
    }

    private func styleBinding(_ item: MenuBarItem) -> Binding<MenuBarStyle> {
        Binding(get: { model.style(item) }, set: { model.setStyle($0, item) })
    }
}

extension MenuBarStyle {
    /// User-visible name shown in the style picker.
    var displayName: LocalizedStringResource {
        switch self {
        case .value: "Symbol & Value"
        case .labelValue: "Label & Value"
        case .graph: "Graph"
        case .ring: "Ring"
        case .bar: "Bar"
        }
    }
}
