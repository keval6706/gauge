import GaugeCore
import GaugeUI
import SwiftUI

/// One menu bar item's page: its header, whether it is shown, how it looks, when it
/// turns red, and its feature's dropdown options.
struct ItemSettingsPane: View {
    /// Space between the warning switch, its label, the slider and the value.
    private static let warningSpacing: CGFloat = 10
    /// Width reserved for the threshold value, so the slider doesn't move as it changes.
    private static let thresholdValueWidth: CGFloat = 44
    /// Space above and below the preview strip and the style tiles inside their row.
    private static let styleRowVerticalPadding: CGFloat = 6

    let model: SettingsModel
    let entry: SettingsModel.Entry

    /// Whether the threshold slider is being dragged; the menu bar updates when it ends.
    @State private var isEditingThreshold = false

    private var item: MenuBarItem { entry.item }
    private var options: MenuBarOptions { model.options(item) }

    var body: some View {
        Form {
            Section {
                SettingsPageHeader(appearance: .item(item))
            }
            Section {
                Toggle("Show in Menu Bar", isOn: enabledBinding)
            }
            Section("Menu Bar Style") {
                styleRow
                if options.style.showsOptionalValue {
                    Toggle(showValueTitle(options.style), isOn: showValueBinding)
                }
                if let rule = item.warningRule {
                    if rule.hasAdjustableThreshold {
                        warningRow(rule)
                    } else {
                        warningSwitch
                    }
                }
            }
            if let settingsView = entry.feature.settingsView(for: item.id) {
                Section("Dropdown") {
                    settingsView
                }
            }
            if let sections = entry.feature.settingsSections(for: item.id) {
                sections
            }
        }
        .formStyle(.grouped)
    }

    /// The preview strip above the style tiles, in one row.
    private var styleRow: some View {
        VStack(spacing: StylePicker.topSpacing) {
            MenuBarPreview(item: item, options: options)
            StylePicker(item: item, options: options) { model.setStyle($0, item) }
        }
        .padding(.vertical, Self.styleRowVerticalPadding)
    }

    /// "Highlight in red above" with its switch first, then the threshold slider and
    /// value, in one row like the mockup.
    private func warningRow(_ rule: WarningRule) -> some View {
        let title = warningTitle(rule)
        let value = item.formatThreshold(options.warningThreshold)
        return LabeledContent {
            HStack(spacing: Self.warningSpacing) {
                Slider(
                    value: thresholdBinding, in: rule.range, step: rule.step,
                    label: { title },
                    onEditingChanged: thresholdEditingChanged
                )
                .labelsHidden()
                .accessibilityValue(Text(verbatim: value))
                Text(verbatim: value)
                    .monospacedDigit()
                    .frame(minWidth: Self.thresholdValueWidth, alignment: .trailing)
                    .accessibilityHidden(true)
            }
            .disabled(!options.warningEnabled)
        } label: {
            HStack(spacing: Self.warningSpacing) {
                // The same small switch the form gives its own toggle rows.
                Toggle(isOn: warningEnabledBinding) { title }
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                    .fixedSize()
                title
                    .accessibilityHidden(true)
            }
        }
    }

    /// A switch-only rule (no threshold to adjust): just the switch, titled by the item.
    private var warningSwitch: some View {
        Toggle(isOn: warningEnabledBinding) {
            Text(item.warningSwitchTitle ?? "Highlight in red")
        }
    }

    private func warningTitle(_ rule: WarningRule) -> Text {
        switch rule.comparison {
        case .above: Text("Highlight in red above")
        case .below: Text("Highlight in red below")
        }
    }

    private func showValueTitle(_ style: MenuBarStyle) -> LocalizedStringKey {
        switch style {
        case .ring: "Show value next to ring"
        case .bar: "Show value next to bar"
        default: "Show value next to graph"
        }
    }

    private func thresholdEditingChanged(_ isEditing: Bool) {
        isEditingThreshold = isEditing
        if !isEditing {
            model.updateMenuBar()
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(get: { model.isEnabled(item) }, set: { model.setEnabled($0, item) })
    }

    private var showValueBinding: Binding<Bool> {
        Binding(get: { options.showValue }, set: { model.setShowValue($0, item) })
    }

    private var warningEnabledBinding: Binding<Bool> {
        Binding(get: { options.warningEnabled }, set: { model.setWarningEnabled($0, item) })
    }

    /// Saved on every step; the menu bar follows when the drag ends, or at once for
    /// changes made without dragging (keyboard, VoiceOver).
    private var thresholdBinding: Binding<Double> {
        Binding(
            get: { options.warningThreshold },
            set: { model.setWarningThreshold($0, item, updatesMenuBar: !isEditingThreshold) })
    }
}
