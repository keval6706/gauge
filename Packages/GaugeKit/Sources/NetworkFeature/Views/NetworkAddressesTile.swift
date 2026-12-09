import GaugeCore
import GaugeUI
import SwiftUI

/// The Addresses tile: the primary interface, its local addresses, the routers, the DNS
/// servers and whether a VPN is connected. Address rows copy when clicked and offer
/// "Copy Address" in their menu. Read locally; nothing is sent.
struct NetworkAddressesTile: View {
    let entries: [AddressEntry]

    var body: some View {
        Tile(title: LocalizedStringResource("Addresses", bundle: .networkFeature)) {
            if entries.isEmpty {
                LoadingIndicator().frame(maxWidth: .infinity)
            } else {
                ForEach(entries) { entry in
                    if entry.isCopyable {
                        CopyableAddressRow(
                            label: entry.label, address: entry.value, spokenLabel: entry.spokenLabel)
                    } else {
                        WrappingValueRow(label: entry.label, value: entry.value)
                    }
                }
            }
        }
    }
}
