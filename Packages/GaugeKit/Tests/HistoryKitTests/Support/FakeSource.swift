import GaugeCore

/// A history source that hands out queued readings, one batch per call, then [].
@MainActor
final class FakeSource: HistorySource {
    let id: FeatureID
    private(set) var queue: [[HistoryValue]]

    init(id: FeatureID = "network", values: [[HistoryValue]] = []) {
        self.id = id
        queue = values
    }

    var historySourceID: FeatureID { id }

    /// Queues `values` for a later call.
    func enqueue(_ values: [HistoryValue]) {
        queue.append(values)
    }

    func historyValues() -> [HistoryValue] {
        queue.isEmpty ? [] : queue.removeFirst()
    }
}

extension FakeSource {
    /// Whether a batch is still waiting to be handed out.
    var hasQueuedValues: Bool { !queue.isEmpty }
}
