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
            AddressRow(
                family: .ipv4, address: section.ipv4, isLoading: section.isLoading(.ipv4), onRefresh: onRefresh)
            AddressRow(
                family: .ipv6, address: section.ipv6, isLoading: section.isLoading(.ipv6), onRefresh: onRefresh)
            if section.detailsLoading {
                LoadingValueRow(label: LocalizedStringResource("Location", bundle: .networkFeature))
                LoadingValueRow(label: LocalizedStringResource("Provider", bundle: .networkFeature))
            } else {
                ValueRow(label: LocalizedStringResource("Location", bundle: .networkFeature), value: section.location)
                ValueRow(label: LocalizedStringResource("Provider", bundle: .networkFeature), value: section.provider)
                    .truncationMode(.middle)
            }
        }
    }
}

/// A row whose value is still loading: its label, and a spinner where the value goes.
private struct LoadingValueRow: View {
    let label: LocalizedStringResource

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
            Spacer(minLength: 8)
            LoadingIndicator()
        }
        .accessibilityElement(children: .combine)
    }
}

/// An address row: click to copy (it says "Copied" for a moment), with a "More actions"
/// button that appears while the pointer is over the row (see ``HoverTracker``).
private struct AddressRow: View {
    let family: IPFamily
    let address: String?
    let isLoading: Bool
    let onRefresh: () -> Void

    @State private var showsCopied = false
    @State private var isHovering = false
    @State private var resetTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let copiedDuration: Duration = .milliseconds(1_200)
    private static let fadeDuration = 0.15

    private var label: LocalizedStringResource {
        switch family {
        case .ipv4: LocalizedStringResource("IPv4", bundle: .networkFeature)
        case .ipv6: LocalizedStringResource("IPv6", bundle: .networkFeature)
        }
    }

    private var canCopy: Bool { PublicAddressSection.canCopy(address) }

    var body: some View {
        HStack(spacing: 4) {
            row
            moreButton
        }
        .background {
            HoverTracker { hovering in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: Self.fadeDuration)) {
                    isHovering = hovering
                }
            }
        }
        .contextMenu { actions }
    }

    @ViewBuilder private var row: some View {
        if isLoading {
            LoadingValueRow(label: label)
        } else if let address, canCopy {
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
            .accessibilityAction(named: Text("Copy Address", bundle: .module)) { copy(address) }
            .accessibilityAction(named: Text("Refresh", bundle: .module), onRefresh)
        } else {
            ValueRow(label: label, value: nil)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(PublicAddressSection.accessibilityLabel(family: family, value: nil))
                .accessibilityAction(named: Text("Refresh", bundle: .module), onRefresh)
        }
    }

    /// Always laid out, so the row doesn't shift; hidden and inert unless hovered.
    private var moreButton: some View {
        Menu {
            actions
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(.secondary)
        .accessibilityLabel(Text("More actions", bundle: .module))
        .opacity(isHovering ? 1 : 0)
        .allowsHitTesting(isHovering)
        .accessibilityHidden(!isHovering)
    }

    @ViewBuilder private var actions: some View {
        Button {
            if let address { copy(address) }
        } label: {
            Text("Copy Address", bundle: .module)
        }
        .disabled(!canCopy)
        Button(action: onRefresh) {
            Text("Refresh", bundle: .module)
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
