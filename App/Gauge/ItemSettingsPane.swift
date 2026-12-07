import GaugeCore
import GaugeUI
import SwiftUI

/// One menu bar item's page: whether it is shown, how it looks, when it turns red, and
/// its feature's dropdown options.
struct ItemSettingsPane: View {
    /// Space between the header icon and its text.
    private static let headerSpacing: CGFloat = 12
    /// Space between "Show in Menu Bar" and the item's summary.
    private static let headerLineSpacing: CGFloat = 2
    /// Space between the warning switch, its label, the slider and the value.
    private static let warningSpacing: CGFloat = 10
    /// Width reserved for the threshold value, so the slider doesn't move as it changes.
    private static let thresholdValueWidth: CGFloat = 44

    let model: SettingsModel
    let entry: SettingsModel.Entry

    /// The padding the Form adds around the style row, measured on screen.
    @State private var rowInset = FormRowInsetReader.fallback
    /// Whether the threshold slider is being dragged; the menu bar updates when it ends.
    @State private var isEditingThreshold = false

    private var item: MenuBarItem { entry.item }
    private var options: MenuBarOptions { model.options(item) }

    var body: some View {
        Form {
            Section {
                header
            }
            Section("Menu Bar Style") {
                styleRow
                if options.style.showsOptionalValue {
                    Toggle(showValueTitle(options.style), isOn: showValueBinding)
                }
                if let rule = item.warningRule {
                    warningRow(rule)
                }
            }
            if let settingsView = entry.feature.settingsView {
                Section("Dropdown") {
                    settingsView
                }
            }
        }
        .formStyle(.grouped)
    }

    private var header: some View {
        Toggle(isOn: enabledBinding) {
            HStack(spacing: Self.headerSpacing) {
                SidebarIcon(symbolName: item.symbolName, tint: item.tint, size: .header)
                VStack(alignment: .leading, spacing: Self.headerLineSpacing) {
                    Text("Show in Menu Bar")
                        .fontWeight(.semibold)
                    if !String(localized: item.summary).isEmpty {
                        Text(item.summary)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .toggleStyle(.switch)
        .accessibilityLabel(Text("Show \(Text(item.title)) in Menu Bar"))
        .accessibilityHint(Text(item.summary))
    }

    /// The preview strip and the style tiles in one row. Their margins inside the group
    /// are exact on every page and macOS version: the Form's own row padding is measured
    /// and only the difference is added.
    private var styleRow: some View {
        VStack(spacing: 0) {
            MenuBarPreview(item: item, options: options)
                .padding(.top, margin(MenuBarPreview.topMargin))
                .padding(.horizontal, margin(MenuBarPreview.horizontalMargin))
            StylePicker(item: item, options: options) { model.setStyle($0, item) }
                .padding(.top, StylePicker.topSpacing)
                .padding(.horizontal, margin(StylePicker.horizontalMargin))
                .padding(.bottom, margin(StylePicker.bottomMargin))
        }
        .background(FormRowInsetReader { rowInset = $0 })
    }

    /// The padding that puts content `target` points from the group's edge.
    private func margin(_ target: CGFloat) -> CGFloat {
        max(0, target - rowInset)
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
                Toggle(isOn: warningEnabledBinding) { title }
                    .toggleStyle(.switch)
                    .labelsHidden()
                title
                    .accessibilityHidden(true)
            }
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
