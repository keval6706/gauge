import GaugeCore
import GaugeUI
import SwiftUI

/// The Combined dropdown: for each chosen module, top to bottom, its name (click it for the
/// module's full dropdown) over its ``Feature/combinedSummary``.
struct CombinedDropdownView: View {
    let features: [any Feature]
    /// Opens `feature`'s full dropdown in place of this one.
    let showModule: @MainActor (any Feature) -> Void

    var body: some View {
        DropdownContainer {
            Text("Combined")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        } content: {
            if features.isEmpty {
                Text("Choose modules for this dropdown in Settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(Array(features.enumerated()), id: \.offset) { _, feature in
                VStack(alignment: .leading, spacing: 6) {
                    titleRow(feature)
                    feature.combinedSummary
                }
            }
        }
    }

    private func titleRow(_ feature: any Feature) -> some View {
        let name = type(of: feature).displayName
        return Button {
            showModule(feature)
        } label: {
            HStack(spacing: 6) {
                GaugeSymbol(type(of: feature).symbolName)
                    .frame(width: 14, height: 14)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(name)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .accessibilityLabel(Text(name))
        .accessibilityHint(Text("Opens the module's full dropdown."))
    }
}
