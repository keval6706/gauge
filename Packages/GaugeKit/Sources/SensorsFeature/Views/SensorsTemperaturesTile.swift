import GaugeCore
import GaugeUI
import SwiftUI

/// The Temperatures tile: one average per category, then every sensor behind "Show all N sensors".
struct SensorsTemperaturesTile: View {
    /// The category averages to list, in display order.
    let groups: [SensorGroup]
    /// Every sensor, for the expandable list.
    let sensors: [Sensor]
    let unit: TemperatureUnit
    /// `.loading` shows a spinner; `.unavailable` shows "—" dimmed.
    let loadState: LoadState
    /// Whether every sensor is listed. Owned by the caller: the dropdown lays its tiles out
    /// twice (as they are, and in a scroll view when they don't fit) and switches between
    /// them as the list grows, so state kept in the tile would be lost on the switch.
    @Binding var isShowingAll: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Space between the "Show all" row and the first sensor.
    private static let listTopPadding: CGFloat = 6

    var body: some View {
        Tile(title: LocalizedStringResource("Temperatures", bundle: .sensorsFeature)) {
            switch loadState {
            case .loading:
                LoadingIndicator().frame(maxWidth: .infinity)
            case .unavailable:
                Text(verbatim: "—")
                    .accessibilityLabel(Text("No data", bundle: .module))
                    .dimmedWhenUnavailable(true)
            case .ready:
                ForEach(groups) { group in
                    groupRow(group)
                }
                VStack(alignment: .leading, spacing: 0) {
                    showAllRow
                    sensorList
                }
            }
        }
    }

    /// The chevron's rotation: right when collapsed, down when expanded.
    static func chevronDegrees(isExpanded: Bool) -> Double { isExpanded ? 90 : 0 }

    /// What VoiceOver reads after the row's title.
    static func accessibilityState(isExpanded: Bool) -> String {
        isExpanded
            ? String(localized: "Expanded", bundle: .module)
            : String(localized: "Collapsed", bundle: .module)
    }

    /// How the list slides down into view and back up out of it: as long as, and with the
    /// same curve as, the dropdown's own resize, so the two move together. `nil` (instant)
    /// with Reduce Motion on.
    static func listAnimation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.25)
    }

    /// The chevron's quarter turn, both ways; `nil` (instant) with Reduce Motion on.
    static func chevronAnimation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.2)
    }

    /// The whole row, chevron and title across the tile's width, toggles the list.
    private var showAllRow: some View {
        Button {
            withAnimation(Self.listAnimation(reduceMotion: reduceMotion)) {
                isShowingAll.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(Self.chevronDegrees(isExpanded: isShowingAll)))
                    .animation(Self.chevronAnimation(reduceMotion: reduceMotion), value: isShowingAll)
                    .frame(width: 10)
                    .accessibilityHidden(true)
                Text(verbatim: SensorsDetailView.showAllTitle(count: sensors.count))
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(verbatim: Self.accessibilityState(isExpanded: isShowingAll)))
    }

    /// Every sensor while expanded. The rows slide down from the top edge of their area
    /// and back up out of it; the area grows and shrinks with them and clips them, so they
    /// never draw over the tile below.
    private var sensorList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isShowingAll {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(sensors) { sensor in
                        ValueRow(
                            label: sensor.label, value: Formatters.temperature(celsius: sensor.celsius, unit: unit))
                    }
                }
                .padding(.top, Self.listTopPadding)
                .transition(.move(edge: .top))
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .clipped()
    }

    private func groupRow(_ group: SensorGroup) -> some View {
        HStack(spacing: 8) {
            Text(group.category.displayName)
            if group.count > 1 {
                Text("avg of \(group.count)", bundle: .module).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(verbatim: Formatters.temperature(celsius: group.averageCelsius, unit: unit))
                .monospacedDigit()
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
