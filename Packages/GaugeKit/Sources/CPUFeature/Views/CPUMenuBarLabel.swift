import GaugeCore
import GaugeUI
import SwiftUI

/// The CPU item's menu bar label, rendered in the user's chosen style.
///
/// Every style leads with the `cpu` SF Symbol and is exposed to VoiceOver as a
/// single "CPU" element whose value is the current percentage. With no live value,
/// `.value` shows "—" and the graph and meters render dimmed.
struct CPUMenuBarLabel: View {
    let model: CPUModel
    let style: MenuBarStyle

    private var fraction: Double? { model.displayedLoad?.total }
    /// The percentage text, or "—" when there is no value yet or data is unavailable.
    private var percentText: String { fraction.map { Formatters.percent($0) } ?? "—" }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "cpu")
                .imageScale(.small)
            content
                .dimmedWhenUnavailable(fraction == nil)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("CPU", bundle: .module))
        .accessibilityValue(percentText)
    }

    @ViewBuilder private var content: some View {
        switch style {
        case .value, .labelValue:
            Text(percentText)
                .monospacedDigit()
        case .graph:
            Sparkline(values: model.history.elements, range: 0...1)
                .frame(width: 40, height: 16)
        case .ring:
            MeterRing(fraction: fraction ?? 0)
        case .bar:
            MeterBar(fraction: fraction ?? 0)
        }
    }
}
