import GaugeCore
import GaugeUI
import SwiftUI

/// The Processes tile: the five processes moving the most data right now, each with its
/// download and upload rates. Sampled only while the dropdown is open.
struct NetworkProcessesTile: View {
    let processes: [ProcessTraffic]?
    let status: SampleStatus
    var options: RateFormatOptions = .standard

    /// A row's value, for example "↓ 52 kB/s  ↑ 4.1 kB/s".
    static func value(_ process: ProcessTraffic, options: RateFormatOptions = .standard) -> String {
        let download = RateFormat.rate(process.download, options: options)
        let upload = RateFormat.rate(process.upload, options: options)
        return "↓ \(download)  ↑ \(upload)"
    }

    var body: some View {
        Tile(title: LocalizedStringResource("Processes", bundle: .networkFeature)) {
            if let processes, status != .unavailable {
                if processes.isEmpty {
                    Text("No network activity", bundle: .module).foregroundStyle(.secondary)
                } else {
                    ForEach(processes) { process in
                        ProcessRow(pid: process.pid, name: process.name, value: Self.value(process, options: options))
                    }
                }
            } else if status == .unavailable {
                Text(verbatim: "—")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("No data", bundle: .module))
            } else {
                LoadingIndicator().frame(maxWidth: .infinity)
            }
        }
    }
}
