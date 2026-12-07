import GaugeCore
import SwiftUI

/// The content of the history hover popover: a range picker above one chart section per spec (spec §5.9).
public struct HistoryWindowView: View {
    /// One load: what came back, for which range and charts, and when.
    struct Loaded {
        let result: HistoryLoadResult
        let key: HistoryRefreshKey
        let now: Date

        var range: HistoryRange { key.range }
    }

    private let charts: [HistoryChartSpec]
    private let load: HistoryLoader
    private let openSettings: @MainActor () -> Void
    @Binding private var range: HistoryRange
    @State private var loaded: Loaded?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Creates the window content.
    ///
    /// When `charts` change identity (another feature's history in the same view), the old
    /// data is dropped and loading starts again.
    ///
    /// - Parameters:
    ///   - charts: The charts to draw, top to bottom.
    ///   - range: The selected range. The owner keeps it so it is remembered for the session
    ///     (spec §5.9); start it at `.day`.
    ///   - load: Fetches the buckets of the charts' series for a range.
    ///   - openSettings: Opens the settings page with the "Keep history" control.
    public init(
        charts: [HistoryChartSpec], range: Binding<HistoryRange>, load: @escaping HistoryLoader,
        openSettings: @escaping @MainActor () -> Void
    ) {
        self.init(charts: charts, range: range, load: load, openSettings: openSettings, loaded: nil)
    }

    /// Creates the content already showing `loaded`, for previews and rendering tests.
    init(
        charts: [HistoryChartSpec], range: Binding<HistoryRange>, load: @escaping HistoryLoader,
        openSettings: @escaping @MainActor () -> Void, loaded: Loaded?
    ) {
        self.charts = charts
        self.load = load
        self.openSettings = openSettings
        _range = range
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
        .task(id: HistoryRefreshKey(range: range, charts: charts)) {
            await refresh(HistoryRefreshKey(range: range, charts: charts))
        }
    }

    /// The loaded data, ignored until the first load for new charts replaces it.
    private var current: Loaded? {
        Self.carriedOver(loaded, into: HistoryRefreshKey(range: range, charts: charts))
    }

    @ViewBuilder private var content: some View {
        switch current?.result {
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
            if let loaded = current, hasPoints(points) {
                VStack(spacing: 20) {
                    ForEach(charts) { spec in
                        HistoryChartView(
                            model: HistoryChartModel(spec: spec, range: loaded.range, points: points),
                            now: loaded.now)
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

    /// `loaded` if it still belongs to the charts of `key` (only the range changed), else nil.
    static func carriedOver(_ loaded: Loaded?, into key: HistoryRefreshKey) -> Loaded? {
        guard let loaded, loaded.key.charts == key.charts else { return nil }
        return loaded
    }

    /// Loads `key` now and then every 10 s (1 Hour) or 60 s until the range or charts change
    /// or the view goes away. Only the first load after a range change animates.
    private func refresh(_ key: HistoryRefreshKey) async {
        loaded = Self.carriedOver(loaded, into: key)
        var animates = loaded != nil && loaded?.range != key.range && !reduceMotion
        while !Task.isCancelled {
            let result = await load(key.seriesKeys, key.range)
            guard !Task.isCancelled else { return }
            let next = Loaded(result: result, key: key, now: .now)
            if animates {
                withAnimation { loaded = next }
            } else {
                loaded = next
            }
            animates = false
            do {
                try await Task.sleep(for: .seconds(Self.refreshInterval(for: key.range)))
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

/// What the window's loading depends on: the range and which charts and series it shows.
struct HistoryRefreshKey: Hashable {
    /// One chart's identity: its id and the series it draws.
    struct Chart: Hashable {
        let id: String
        let seriesKeys: [String]
    }

    let range: HistoryRange
    let charts: [Chart]

    init(range: HistoryRange, charts: [HistoryChartSpec]) {
        self.range = range
        self.charts = charts.map { Chart(id: $0.id, seriesKeys: $0.seriesKeys) }
    }

    /// Every series to load, in chart order.
    var seriesKeys: [String] { charts.flatMap(\.seriesKeys) }
}
