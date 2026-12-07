import GaugeCore
import SwiftUI

/// The content of the history panel: a range picker above one chart section per spec (spec §5.9).
public struct HistoryWindowView: View {
    /// One load: what came back, for which range, and when.
    struct Loaded {
        let result: HistoryLoadResult
        let range: HistoryRange
        let now: Date
    }

    private let charts: [HistoryChartSpec]
    private let load: HistoryLoader
    private let openSettings: @MainActor () -> Void
    @State private var range: HistoryRange
    @State private var loaded: Loaded?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Creates the window content.
    ///
    /// - Parameters:
    ///   - charts: The charts to draw, top to bottom.
    ///   - load: Fetches the buckets of the charts' series for a range.
    ///   - openSettings: Opens the settings page with the "Keep history" control.
    public init(
        charts: [HistoryChartSpec], load: @escaping HistoryLoader,
        openSettings: @escaping @MainActor () -> Void
    ) {
        self.init(charts: charts, load: load, openSettings: openSettings, range: .day, loaded: nil)
    }

    /// Creates the content already showing `loaded`, for previews and rendering tests.
    init(
        charts: [HistoryChartSpec], load: @escaping HistoryLoader,
        openSettings: @escaping @MainActor () -> Void, range: HistoryRange, loaded: Loaded?
    ) {
        self.charts = charts
        self.load = load
        self.openSettings = openSettings
        _range = State(initialValue: range)
        _loaded = State(initialValue: loaded)
    }

    /// The window content.
    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker(selection: $range) {
                ForEach(HistoryRange.allCases) { range in
                    Text(range.title).tag(range)
                }
            } label: {
                Text("History", bundle: .module)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .frame(maxWidth: .infinity)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
        .task(id: range) { await refresh(range) }
    }

    @ViewBuilder private var content: some View {
        switch loaded?.result {
        case nil:
            LoadingIndicator()
        case .off:
            ContentUnavailableView {
                Label {
                    Text("History Is Off", bundle: .module)
                } icon: {
                    Image(systemName: "clock")
                }
            } actions: {
                Button {
                    openSettings()
                } label: {
                    Text("Open Settings…", bundle: .module)
                }
            }
        case .unavailable:
            ContentUnavailableView {
                Label {
                    Text("History Isn't Available", bundle: .module)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            }
        case .points(let points):
            if let loaded, hasPoints(points) {
                VStack(spacing: 20) {
                    ForEach(charts) { spec in
                        HistoryChartView(spec: spec, range: loaded.range, points: points, now: loaded.now)
                    }
                }
            } else {
                ContentUnavailableView {
                    Label {
                        Text("No History Yet", bundle: .module)
                    } icon: {
                        Image(systemName: "chart.xyaxis.line")
                    }
                }
            }
        }
    }

    private func hasPoints(_ points: [String: [HistoryPoint]]) -> Bool {
        charts.flatMap(\.seriesKeys).contains { !(points[$0] ?? []).isEmpty }
    }

    /// Loads `range` now and then every 10 s (1 Hour) or 60 s until the range changes or the
    /// view goes away. Only the first load after a range change animates.
    private func refresh(_ range: HistoryRange) async {
        let keys = charts.flatMap(\.seriesKeys)
        var animates = loaded != nil && loaded?.range != range && !reduceMotion
        while !Task.isCancelled {
            let result = await load(keys, range)
            guard !Task.isCancelled else { return }
            let next = Loaded(result: result, range: range, now: .now)
            if animates {
                withAnimation { loaded = next }
            } else {
                loaded = next
            }
            animates = false
            do {
                try await Task.sleep(for: .seconds(Self.refreshInterval(for: range)))
            } catch {
                return  // Cancelled: the range changed or the view went away.
            }
        }
    }

    /// Seconds between reloads of `range`.
    static func refreshInterval(for range: HistoryRange) -> Int {
        range == .hour ? 10 : 60
    }
}
