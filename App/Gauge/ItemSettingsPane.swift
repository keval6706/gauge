import GaugeCore
import GaugeUI
import SwiftUI

/// One menu bar item's page: whether it is shown, how it looks, when it turns red, and
/// its feature's dropdown options.
struct ItemSettingsPane: View {
    let model: SettingsModel
    let entry: SettingsModel.Entry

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
                    warningRows(rule)
                }
            }
            if let settingsView = entry.feature.settingsView {
                settingsView
            }
        }
        .formStyle(.grouped)
    }

    private var header: some View {
        Toggle(isOn: enabledBinding) {
            HStack(spacing: 12) {
                SidebarIcon(symbolName: item.symbolName, tint: item.tint, size: .header)
                VStack(alignment: .leading, spacing: 2) {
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
    }

    /// The preview strip and the style tiles, in one row with explicit spacing so it is
    /// the same on every page and every macOS version.
    private var styleRow: some View {
        VStack(spacing: 0) {
            MenuBarPreview(item: item, options: options)
                .padding(.top, MenuBarPreview.topPadding)
                .padding(.horizontal, MenuBarPreview.horizontalPadding)
            StylePicker(item: item, options: options) { model.setStyle($0, item) }
                .padding(.top, StylePicker.topPadding)
                .padding(.horizontal, StylePicker.horizontalPadding)
                .padding(.bottom, StylePicker.bottomPadding)
        }
        .listRowInsets(EdgeInsets())
    }

    @ViewBuilder private func warningRows(_ rule: WarningRule) -> some View {
        Toggle("Highlight in red", isOn: warningEnabledBinding)
        LabeledContent {
            HStack(spacing: 10) {
                Slider(value: thresholdBinding(rule), in: rule.range, step: rule.step) {
                    comparisonLabel(rule)
                }
                .labelsHidden()
                .accessibilityValue(Text(verbatim: item.formatThreshold(options.warningThreshold)))
                Text(verbatim: item.formatThreshold(options.warningThreshold))
                    .monospacedDigit()
                    .frame(minWidth: 44, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        } label: {
            comparisonLabel(rule)
        }
        .disabled(!options.warningEnabled)
    }

    private func comparisonLabel(_ rule: WarningRule) -> Text {
        switch rule.comparison {
        case .above: Text("Above")
        case .below: Text("Below")
        }
    }

    private func showValueTitle(_ style: MenuBarStyle) -> LocalizedStringKey {
        switch style {
        case .ring: "Show value next to ring"
        case .bar: "Show value next to bar"
        default: "Show value next to graph"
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

    private func thresholdBinding(_ rule: WarningRule) -> Binding<Double> {
        Binding(
            get: { min(max(options.warningThreshold, rule.range.lowerBound), rule.range.upperBound) },
            set: { model.setWarningThreshold($0, item) })
    }
}
