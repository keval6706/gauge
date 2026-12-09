import GaugeCore
import GaugeUI
import SwiftUI

/// The Network dropdown: ↓/↑ rates, a mirrored history chart, each adapter's rates and
/// address, the public addresses when that option is on, and the totals for this session
/// (native-ui spec §5.2).
struct NetworkDetailView: View {
    let model: NetworkModel
    let preferences: NetworkPreferences
    let publicAddresses: PublicAddressModel
    let localNetwork: LocalNetworkModel
    let processes: NetworkProcessModel

    private var usage: NetworkUsage? { model.displayedUsage }

    private var rows: [InterfaceRow] {
        NetworkPresentation.rows(
            snapshot: model.latest, usage: usage, showInactive: preferences.showInactiveAdapters,
            showWiFiName: preferences.showWiFiName)
    }

    private var context: String? {
        guard model.latest != nil else { return nil }
        let ssid = preferences.showWiFiName ? model.latest?.wifi?.ssid : nil
        return NetworkPresentation.headerContext(rows: rows, primary: model.latest?.primaryInterface, ssid: ssid)
    }

    var body: some View {
        DropdownContainer {
            DropdownHeader(
                title: NetworkMonitor.displayName, context: context,
                values: [
                    .init(symbol: "arrow.down", label: Self.resource("Download"), value: rate(usage?.download)),
                    .init(symbol: "arrow.up", label: Self.resource("Upload"), value: rate(usage?.upload)),
                ])
        } content: {
            NetworkHistoryTile(model: model, options: preferences.rateFormat, layout: preferences.graphLayout)
            NetworkInterfacesTile(
                rows: rows, loadState: LoadState(status: model.status, hasData: model.latest != nil),
                options: preferences.rateFormat, showsBSDNames: preferences.showBSDNames)
            NetworkAddressesTile(
                entries: AddressesPresentation.entries(
                    configuration: localNetwork.configuration, ports: model.latest?.ports ?? []))
            if preferences.showPublicAddress {
                NetworkPublicAddressTile(
                    section: publicAddresses.section, service: preferences.publicAddressService,
                    updatedAt: publicAddresses.updatedAt
                ) { publicAddresses.refresh() }
            }
            NetworkProcessesTile(
                processes: processes.processes, status: processes.status, options: preferences.rateFormat)
            NetworkSessionTile(received: model.sessionReceived, sent: model.sessionSent)
        }
    }

    private static func resource(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .networkFeature)
    }

    private func rate(_ value: Double?) -> String {
        value.map { RateFormat.rate($0, options: preferences.rateFormat) } ?? "—"
    }
}
