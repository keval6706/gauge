import AppKit
import GaugeUI
import SwiftUI

/// The App Switcher's Settings page: permissions, shortcuts, layout, options, what's listed,
/// rules by app and previews.
struct SwitcherSettingsView: View {
    let switcher: AppSwitcher
    @Bindable var preferences: SwitcherPreferences

    init(switcher: AppSwitcher) {
        self.switcher = switcher
        preferences = switcher.preferences
    }

    var body: some View {
        Group {
            SwitcherPermissionsSection(switcher: switcher, needsScreenRecording: preferences.layout != .simple)
            SwitcherShortcutsSection(switcher: switcher, preferences: preferences)
            Section {
                SwitcherLayoutPicker(layout: $preferences.layout)
            } header: {
                Text("Layout", bundle: .module)
            }
            optionsSection
            SwitcherListedSection(preferences: preferences)
            SwitcherAppRulesSection(preferences: preferences)
            SwitcherPreviewsSection(preferences: preferences)
        }
        .disabled(!preferences.isEnabled)
        .onChange(of: preferences.appsShortcut) { _, _ in switcher.apply() }
        .onChange(of: preferences.windowsShortcut) { _, _ in switcher.apply() }
        .onChange(of: preferences.allWindowsShortcut) { _, _ in switcher.apply() }
        .onChange(of: preferences.usesAllWindowsShortcut) { _, _ in switcher.apply() }
        .onChange(of: preferences.replacesSystemSwitcher) { _, _ in switcher.apply() }
    }

    private var optionsSection: some View {
        Section {
            LabeledContent {
                HStack {
                    Slider(value: delayBinding, in: 0...500, step: 25)
                        .frame(width: 160)
                        .labelsHidden()
                    Text(verbatim: "\(preferences.appearanceDelay) ms")
                        .monospacedDigit()
                        .frame(width: 56, alignment: .trailing)
                }
            } label: {
                Text("Appearance delay", bundle: .module)
                Text("A quick tap switches back without showing the panel.", bundle: .module)
            }
            SettingsPicker(selection: $preferences.maximumColumns) {
                Text("Auto", bundle: .module).tag(0)
                ForEach(2...10, id: \.self) { Text(verbatim: "\($0)").tag($0) }
            } label: {
                Text("Maximum columns", bundle: .module)
                Text("Handy on wide displays.", bundle: .module)
            }
            SettingsPicker(selection: $preferences.previewSize) {
                Text("Small", bundle: .module).tag(SwitcherPreferences.PreviewSize.small)
                Text("Normal", bundle: .module).tag(SwitcherPreferences.PreviewSize.normal)
                Text("Large", bundle: .module).tag(SwitcherPreferences.PreviewSize.large)
                Text("Extra large", bundle: .module).tag(SwitcherPreferences.PreviewSize.extraLarge)
            } label: {
                Text("Preview size", bundle: .module)
            }
            Toggle(isOn: $preferences.oneEntryPerApp) {
                Text("Show one entry per app", bundle: .module)
                Text("Groups an app’s windows into one entry.", bundle: .module)
            }
            Toggle(isOn: $preferences.instantSelection) {
                Text("Instant selection", bundle: .module)
                Text("Moves the highlight without animation.", bundle: .module)
            }
            Toggle(isOn: $preferences.ignoresHover) {
                Text("Ignore hover", bundle: .module)
                Text("Only keys, scrolling and clicks move the highlight.", bundle: .module)
            }
            if preferences.layout != .previews {
                Toggle(isOn: $preferences.showsHints) {
                    Text("Show shortcut hints", bundle: .module)
                }
            }
            Toggle(isOn: $preferences.minimalPreviews) {
                Text("Minimal previews", bundle: .module)
                Text("Hides titles, badges and buttons on cards.", bundle: .module)
            }
        } header: {
            Text("Options", bundle: .module)
        }
    }

    private var delayBinding: Binding<Double> {
        Binding(
            get: { Double(preferences.appearanceDelay) },
            set: { preferences.appearanceDelay = SwitcherPreferences.clampedDelay(Int($0)) })
    }
}

/// The three layouts, drawn as small pictures.
struct SwitcherLayoutPicker: View {
    @Binding var layout: SwitcherPreferences.Layout

    var body: some View {
        HStack(spacing: 12) {
            tile(.previews, Text("Window previews", bundle: .module), Text("One preview per window.", bundle: .module))
            tile(
                .icons, Text("Large icons", bundle: .module),
                Text("One icon per app, its windows above.", bundle: .module))
            tile(
                .simple, Text("Simple list", bundle: .module),
                Text("Icons and titles, no pictures. Needs no Screen Recording.", bundle: .module))
        }
        .padding(.vertical, 4)
    }

    private func tile(_ value: SwitcherPreferences.Layout, _ name: Text, _ caption: Text) -> some View {
        let selected = layout == value
        return Button {
            layout = value
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                sketch(value)
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
                    .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                name.font(.system(size: 12, weight: .medium))
                caption.font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.10) : .clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(selected ? Color.accentColor.opacity(0.55) : .primary.opacity(0.1)))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private func sketch(_ value: SwitcherPreferences.Layout) -> some View {
        let gray = Color.gray
        switch value {
        case .previews:
            HStack(spacing: 4) {
                ForEach(0..<3) { index in
                    RoundedRectangle(cornerRadius: 3).fill(index == 1 ? Color.accentColor : gray).frame(
                        width: 30, height: 22)
                }
            }
        case .icons:
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<4) { index in
                    RoundedRectangle(cornerRadius: 4).fill(index == 1 ? Color.accentColor : gray)
                        .frame(width: index == 1 ? 22 : 18, height: index == 1 ? 22 : 18)
                }
            }
        case .simple:
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3).fill(Color.accentColor).frame(width: 14, height: 14)
                Capsule().fill(gray).frame(width: 40, height: 6)
                RoundedRectangle(cornerRadius: 3).fill(gray).frame(width: 14, height: 14)
            }
        }
    }
}
