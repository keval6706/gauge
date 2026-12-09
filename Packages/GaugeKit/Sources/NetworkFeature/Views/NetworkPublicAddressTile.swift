import AppKit
import GaugeUI
import SwiftUI

/// The Public Address tile: IPv4, IPv6, location and provider, each with a spinner in
/// place of its value while its lookup runs. An address row copies its address when clicked, and offers "Copy
/// Address" and "Refresh" from a button shown on hover, a context menu and VoiceOver.
struct NetworkPublicAddressTile: View {
    let section: PublicAddressSection
    /// Looks both families up again.
    let onRefresh: () -> Void

    var body: some View {
        Tile(title: LocalizedStringResource("Public Address", bundle: .networkFeature)) {
            addressRow(.ipv4)
            addressRow(.ipv6)
            if section.detailsLoading {
                LoadingValueRow(label: LocalizedStringResource("Location", bundle: .networkFeature))
                LoadingValueRow(label: LocalizedStringResource("Provider", bundle: .networkFeature))
            } else {
                WrappingValueRow(
                    label: LocalizedStringResource("Location", bundle: .networkFeature), value: section.location)
                WrappingValueRow(
                    label: LocalizedStringResource("Provider", bundle: .networkFeature), value: section.provider)
            }
        }
    }

    private func addressRow(_ family: IPFamily) -> some View {
        let label =
            family == .ipv4
            ? LocalizedStringResource("IPv4", bundle: .networkFeature)
            : LocalizedStringResource("IPv6", bundle: .networkFeature)
        let address = section.address(for: family)
        return CopyableAddressRow(
            label: label, address: address,
            spokenLabel: PublicAddressSection.accessibilityLabel(family: family, value: address),
            isLoading: section.isLoading(family), onRefresh: onRefresh)
    }
}
