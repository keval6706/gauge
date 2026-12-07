import GaugeCore
import GaugeUI
import SwiftUI

/// The CPU popover: overall usage, a history graph, per-core load and the busiest processes.
///
/// Built only from standard `Form` controls so it matches the system's look in light,
/// dark and increased-contrast modes without any custom styling.
struct CPUDetailView: View {
    let model: CPUModel

    private var load: CPULoad? { model.displayedLoad }

    var body: some View {
        Form {
            usageSection
            coresSection
            processesSection
        }
        .formStyle(.grouped)
        .frame(width: 320, height: 480)
    }

    private var usageSection: some View {
        Section {
            row(Text("Total", bundle: .module), percent(load?.total))
            row(Text("User", bundle: .module), percent(load?.user))
            row(Text("System", bundle: .module), percent(load?.system))
            Sparkline(values: model.history.elements, range: 0...1)
                .frame(height: 40)
                .dimmedWhenUnavailable(load == nil)
                .accessibilityLabel(Text("CPU history", bundle: .module))
        } header: {
            Text("Usage", bundle: .module)
        }
    }

    private var coresSection: some View {
        Section {
            if let perCore = load?.perCore, !perCore.isEmpty {
                ForEach(Array(perCore.enumerated()), id: \.offset) { index, fraction in
                    LabeledContent {
                        Gauge(value: min(max(fraction, 0), 1)) { EmptyView() }
                            .gaugeStyle(.accessoryLinearCapacity)
                            .frame(width: 140)
                    } label: {
                        coreName(index)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(coreName(index))
                    .accessibilityValue(percent(fraction))
                }
            } else {
                placeholder
            }
        } header: {
            Text("Cores", bundle: .module)
        }
    }

    private var processesSection: some View {
        Section {
            if model.topProcesses.isEmpty || load == nil {
                placeholder
            } else {
                ForEach(model.topProcesses) { process in
                    // Not `Formatters.percent`: a process can use more than one core,
                    // so values above 100% are meaningful and must not be clamped.
                    LabeledContent(
                        process.name,
                        value: process.fraction.formatted(.percent.precision(.fractionLength(0))))
                }
            }
        } header: {
            Text("Top Processes", bundle: .module)
        } footer: {
            // Without privileges, proc_pid_rusage fails for other users' and system processes.
            Text("Processes of other users and the system aren't shown.", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var placeholder: some View {
        Text(verbatim: "—")
            .foregroundStyle(.secondary)
            .accessibilityLabel(Text("No data", bundle: .module))
    }

    private func row(_ title: Text, _ value: String) -> some View {
        LabeledContent {
            Text(value)
        } label: {
            title
        }
    }

    /// "Core 1", "Core 2", ... counted from 1.
    private func coreName(_ index: Int) -> Text {
        Text("Core \(index + 1)", bundle: .module)
    }

    private func percent(_ fraction: Double?) -> String {
        fraction.map { Formatters.percent($0) } ?? "—"
    }
}
