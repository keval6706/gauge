import Foundation
import GaugeCore
import GaugeUI
import SwiftUI
import SystemKit

/// The Fans tile: each fan's speed, and a bar showing where it sits between its minimum
/// and maximum speed.
struct SensorsFansTile: View {
    /// Every fan, by index.
    let fans: [FanReading]
    /// `.loading` shows a spinner; `.unavailable` shows "—" and dims the rows.
    let loadState: LoadState

    var body: some View {
        Tile(title: LocalizedStringResource("Fans", bundle: .sensorsFeature)) {
            if loadState == .loading {
                LoadingIndicator().frame(maxWidth: .infinity)
            } else {
                ForEach(fans, id: \.index) { fan in
                    fanRow(fan)
                }
                .dimmedWhenUnavailable(loadState == .unavailable)
            }
        }
    }

    /// The fan's speed range, for example "1,350 rpm – 5,777 rpm".
    static func rangeText(_ fan: FanReading, locale: Locale = .autoupdatingCurrent) -> String {
        "\(SensorFormat.rpm(fan.minimumRPM, locale: locale)) – \(SensorFormat.rpm(fan.maximumRPM, locale: locale))"
    }

    private func fanRow(_ fan: FanReading) -> some View {
        let fraction = fanFraction(fan)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Fan \(fan.index + 1)", bundle: .module)
                Spacer(minLength: 8)
                Text(verbatim: loadState == .unavailable ? "—" : SensorFormat.rpm(fan.rpm))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            ProgressView(value: fraction ?? 0)
                .tint(GaugeColor.capacity)
                .dimmedWhenUnavailable(fraction == nil)
                .accessibilityHidden(true)
            Text(verbatim: Self.rangeText(fan))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
