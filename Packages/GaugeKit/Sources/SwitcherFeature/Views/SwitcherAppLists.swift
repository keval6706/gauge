import AppKit
import GaugeUI
import SwiftUI
import UniformTypeIdentifiers

/// Rules by app: list one without windows, only its windows, or never.
struct SwitcherAppRulesSection: View {
    @Bindable var preferences: SwitcherPreferences

    var body: some View {
        Section {
            ForEach(sortedRules, id: \.id) { rule in
                HStack {
                    AppLabel(bundleID: rule.id)
                    Spacer()
                    Picker(selection: binding(rule.id)) {
                        Text("Show without windows", bundle: .module).tag(
                            SwitcherPreferences.AppRule.showWithoutWindows)
                        Text("Windows only", bundle: .module).tag(SwitcherPreferences.AppRule.windowsOnly)
                        Text("Never show", bundle: .module).tag(SwitcherPreferences.AppRule.never)
                    } label: {
                        Text("Rule for \(AppLabel.name(rule.id))", bundle: .module)
                    }
                    .labelsHidden()
                    .fixedSize()
                    Button {
                        preferences.appRules[rule.id] = nil
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help(Text("Remove", bundle: .module))
                    .accessibilityLabel(Text("Remove", bundle: .module))
                }
            }
            LabeledContent {
                Button {
                    if let id = AppChooser.choose() { preferences.appRules[id] = .showWithoutWindows }
                } label: {
                    Text("Add an App…", bundle: .module)
                }
                .centeredInFormRow()
            } label: {
                Text("Apps without a rule follow the choices above.", bundle: .module)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Rules by app", bundle: .module)
        }
    }

    private var sortedRules: [(id: String, rule: SwitcherPreferences.AppRule)] {
        preferences.appRules.map { ($0.key, $0.value) }
            .sorted { AppLabel.name($0.id).localizedStandardCompare(AppLabel.name($1.id)) == .orderedAscending }
    }

    private func binding(_ id: String) -> Binding<SwitcherPreferences.AppRule> {
        Binding(
            get: { preferences.appRules[id] ?? .showWithoutWindows },
            set: { preferences.appRules[id] = $0 })
    }
}

/// Apps in front of which no window pictures are taken, such as games.
struct SwitcherPreviewsSection: View {
    @Bindable var preferences: SwitcherPreferences

    var body: some View {
        Section {
            ForEach(preferences.previewPausedApps, id: \.self) { id in
                HStack {
                    AppLabel(bundleID: id)
                    Spacer()
                    Button {
                        preferences.previewPausedApps.removeAll { $0 == id }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help(Text("Remove", bundle: .module))
                    .accessibilityLabel(Text("Remove", bundle: .module))
                }
            }
            LabeledContent {
                Button {
                    if let id = AppChooser.choose(), !preferences.previewPausedApps.contains(id) {
                        preferences.previewPausedApps.append(id)
                    }
                } label: {
                    Text("Add an App…", bundle: .module)
                }
            } label: {
                Text("Pause previews in these apps", bundle: .module)
                Text("No window pictures are taken while one of these is in front, such as a game.", bundle: .module)
            }
        } header: {
            Text("Previews", bundle: .module)
        }
    }
}

/// An app's icon and name, found by its bundle id.
struct AppLabel: View {
    let bundleID: String

    var body: some View {
        HStack(spacing: 8) {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20)
            }
            Text(verbatim: Self.name(bundleID))
        }
    }

    static func name(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

/// Asks for an app with an open panel and gives its bundle id.
@MainActor
enum AppChooser {
    static func choose() -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return Bundle(url: url)?.bundleIdentifier
    }
}
