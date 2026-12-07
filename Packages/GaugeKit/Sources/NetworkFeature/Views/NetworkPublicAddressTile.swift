import AppKit
import GaugeUI
import SwiftUI

/// The Public Address tile: IPv4, IPv6, location and provider, with a spinner until both
/// lookups finish. Clicking an address copies it.
struct NetworkPublicAddressTile: View {
    let section: PublicAddressSection

    var body: some View {
        Tile(title: LocalizedStringResource("Public Address", bundle: .networkFeature)) {
            if section.isLoading {
                LoadingIndicator().frame(maxWidth: .infinity)
            } else {
                CopyableAddressRow(family: .ipv4, address: section.ipv4)
                CopyableAddressRow(family: .ipv6, address: section.ipv6)
                ValueRow(label: LocalizedStringResource("Location", bundle: .networkFeature), value: section.location)
                ValueRow(label: LocalizedStringResource("Provider", bundle: .networkFeature), value: section.provider)
                    .truncationMode(.middle)
            }
        }
    }
}

/// An address row that copies the address when clicked and says "Copied" for a moment.
private struct CopyableAddressRow: View {
    let family: IPFamily
    let address: String?

    @State private var showsCopied = false
    @State private var resetTask: Task<Void, Never>?

    private static let copiedDuration: Duration = .milliseconds(1_200)

    private var label: LocalizedStringResource {
        switch family {
        case .ipv4: LocalizedStringResource("IPv4", bundle: .networkFeature)
        case .ipv6: LocalizedStringResource("IPv6", bundle: .networkFeature)
        }
    }

    var body: some View {
        if let address {
            Button {
                copy(address)
            } label: {
                ValueRow(label: label, value: showsCopied ? String(localized: "Copied", bundle: .module) : address)
                    .truncationMode(.middle)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text("Click to copy", bundle: .module))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(PublicAddressSection.accessibilityLabel(family: family, value: address))
            .accessibilityHint(Text("Copies the address", bundle: .module))
            .accessibilityAddTraits(.isButton)
        } else {
            ValueRow(label: label, value: nil)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(PublicAddressSection.accessibilityLabel(family: family, value: nil))
        }
    }

    private func copy(_ address: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(address, forType: .string)
        showsCopied = true
        resetTask?.cancel()
        resetTask = Task {
            try? await Task.sleep(for: Self.copiedDuration)
            guard !Task.isCancelled else { return }
            showsCopied = false
        }
    }
}
