import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// One part of the breakdown bar.
struct BreakdownSegment: Equatable {
    /// Stable identifier: "app", "wired" or "compressed".
    let id: String
    let color: Color
    /// Share of physical memory, in 0...1.
    let fraction: Double
}

/// The Breakdown tile: a stacked bar of App, Wired and Compressed memory, a row for each,
/// then swap used.
struct MemoryBreakdownTile: View {
    /// The latest usage; `nil` while loading or when unavailable.
    let usage: MemoryUsage?
    /// Swap usage; `nil` when unknown.
    let swap: SwapUsage?
    let loadState: LoadState
    @Environment(\.dropdownPalette) private var palette

    private static let barHeight: CGFloat = 6
    private static let dotSize: CGFloat = 7

    private struct Part {
        let id: String
        let label: LocalizedStringResource
        let color: Color
        let bytes: UInt64
    }

    var body: some View {
        Tile(title: LocalizedStringResource("Breakdown", bundle: .memoryFeature)) {
            bar
            ForEach(Self.parts(of: usage, palette: palette), id: \.id) { part in
                row(part)
            }
            Divider()
            HStack {
                Text("Swap Used", bundle: .module)
                Spacer(minLength: 8)
                Text(verbatim: loadState == .loading ? "" : Self.swapText(swap))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
            .accessibilityElement(children: .combine)
        }
    }

    /// The bar's segments, left to right: each part's share of physical memory. Parts that
    /// add up to more than physical memory are scaled down to fit, keeping their ratios.
    /// Empty when physical memory is 0.
    static func segments(for usage: MemoryUsage, palette: DropdownPalette = DropdownPalette()) -> [BreakdownSegment] {
        guard usage.physicalBytes > 0 else { return [] }
        let parts = parts(of: usage, palette: palette)
        let total = Double(parts.reduce(0) { $0 + $1.bytes })
        let whole = max(Double(usage.physicalBytes), total)
        return parts.map { BreakdownSegment(id: $0.id, color: $0.color, fraction: Double($0.bytes) / whole) }
    }

    /// Swap used, in memory units; "—" when unknown.
    static func swapText(_ swap: SwapUsage?) -> String {
        guard let swap else { return "—" }
        return Formatters.bytes(Int64(clamping: swap.usedBytes), style: .memory)
    }

    private static func parts(of usage: MemoryUsage?, palette: DropdownPalette) -> [Part] {
        [
            Part(
                id: "app", label: LocalizedStringResource("App", bundle: .memoryFeature),
                color: palette.color(MemoryDropdown.app),
                bytes: usage?.appBytes ?? 0),
            Part(
                id: "wired", label: LocalizedStringResource("Wired", bundle: .memoryFeature),
                color: palette.color(MemoryDropdown.wired), bytes: usage?.wiredBytes ?? 0),
            Part(
                id: "compressed", label: LocalizedStringResource("Compressed", bundle: .memoryFeature),
                color: palette.color(MemoryDropdown.compressed), bytes: usage?.compressedBytes ?? 0),
        ]
    }

    private var bar: some View {
        let segments = usage.map { Self.segments(for: $0, palette: palette) } ?? []
        return GeometryReader { geometry in
            HStack(spacing: 0) {
                ForEach(segments, id: \.id) { segment in
                    Rectangle()
                        .fill(segment.color)
                        .frame(width: geometry.size.width * segment.fraction)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: Self.barHeight)
        .background(.quaternary)
        .clipShape(Capsule())
        .dimmedWhenUnavailable(loadState == .unavailable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Memory breakdown", bundle: .module))
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        guard usage != nil else { return String(localized: "No data", bundle: .module) }
        return Self.parts(of: usage, palette: palette)
            .map { "\(String(localized: $0.label)) \(bytesText($0.bytes))" }
            .formatted(.list(type: .and, width: .narrow))
    }

    private func row(_ part: Part) -> some View {
        HStack {
            Circle().fill(part.color).frame(width: Self.dotSize, height: Self.dotSize)
            Text(part.label)
            Spacer(minLength: 8)
            Text(verbatim: value(part.bytes))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    /// A row value: empty while loading, "—" when unavailable.
    private func value(_ bytes: UInt64) -> String {
        if usage != nil { return bytesText(bytes) }
        return loadState == .loading ? "" : "—"
    }

    private func bytesText(_ bytes: UInt64) -> String {
        Formatters.bytes(Int64(clamping: bytes), style: .memory)
    }
}
