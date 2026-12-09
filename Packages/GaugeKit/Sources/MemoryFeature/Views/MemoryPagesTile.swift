import GaugeCore
import GaugeUI
import SwiftUI

/// The Pages tile: pages read in from disk and written out to disk per second.
struct MemoryPagesTile: View {
    /// The latest rates; `nil` until two samples have arrived, or when unavailable.
    let rates: PageRates?
    let loadState: LoadState

    /// `pagesPerSecond` as whole pages per second, for example "30/s"; "—" when unknown.
    static func rateText(_ pagesPerSecond: Double?) -> String {
        guard let pagesPerSecond, pagesPerSecond.isFinite else { return "—" }
        let count = max(pagesPerSecond, 0).formatted(.number.precision(.fractionLength(0)))
        return String(localized: "\(count)/s", bundle: .module)
    }

    var body: some View {
        Tile(title: LocalizedStringResource("Pages", bundle: .memoryFeature)) {
            ValueRow(
                label: LocalizedStringResource("Page-ins", bundle: .memoryFeature),
                value: value(rates?.pageInsPerSecond))
            ValueRow(
                label: LocalizedStringResource("Page-outs", bundle: .memoryFeature),
                value: value(rates?.pageOutsPerSecond))
        }
        .font(.callout)
    }

    /// A row value: empty while loading, "—" when unavailable.
    private func value(_ rate: Double?) -> String? {
        if let rate { return Self.rateText(rate) }
        return loadState == .loading ? "" : nil
    }
}
