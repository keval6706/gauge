import GaugeCore
import GaugeUI
import SwiftUI

/// The Interfaces tile: one block per Wi-Fi or Ethernet adapter, then the public IP when known.
struct NetworkInterfacesTile: View {
    let rows: [InterfaceRow]
    let publicAddress: String?
    let loadState: LoadState

    /// The lines under a connected adapter: its address, then the Wi-Fi link details.
    ///
    /// They are separate lines so that neither is cut short: on one line, a 320 pt
    /// dropdown has no room for an address plus signal, rate and channel.
    static func detailLines(address: String?, wifiDetail: String?) -> [String] {
        [address, wifiDetail].compactMap { $0 }
    }

    var body: some View {
        Tile(title: LocalizedStringResource("Interfaces", bundle: .networkFeature)) {
            if rows.isEmpty {
                emptyState
            } else {
                ForEach(rows) { row in
                    block(for: row)
                }
            }
            if let publicAddress {
                ValueRow(label: LocalizedStringResource("Public IP", bundle: .networkFeature), value: publicAddress)
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        switch loadState {
        case .loading:
            LoadingIndicator().frame(maxWidth: .infinity)
        case .unavailable:
            Text(verbatim: "—")
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("No data", bundle: .module))
        case .ready:
            Text("No network adapters", bundle: .module).foregroundStyle(.secondary)
        }
    }

    private func block(for row: InterfaceRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(verbatim: row.displayName).lineLimit(1)
                Spacer(minLength: 8)
                trailing(for: row)
            }
            if case .connected(_, let address) = row.state {
                ForEach(Self.detailLines(address: address, wifiDetail: row.wifiDetail), id: \.self) { line in
                    Text(verbatim: line)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func trailing(for row: InterfaceRow) -> some View {
        switch row.state {
        case .connected(let rate, _):
            Text(verbatim: "↓ \(rateText(rate?.download))  ↑ \(rateText(rate?.upload))")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
        case .notConnected:
            Text("Not Connected", bundle: .module).foregroundStyle(.secondary)
        case .off:
            Text("Off", bundle: .module).foregroundStyle(.secondary)
        }
    }

    private func rateText(_ value: Double?) -> String {
        value.map { RateFormat.rate($0) } ?? "—"
    }
}
