import GaugeCore
import Observation

/// The processes moving the most network data, sampled only while the dropdown is open.
///
/// ``open()`` starts a loop off the main actor: one `nettop` sample (about a second), a
/// short ``pause``, and again, until ``close()``. A failed sample keeps the last list and
/// marks it stale; repeated failures mark it unavailable.
@MainActor
@Observable
final class NetworkProcessModel {
    /// How many processes the tile lists.
    static let limit = 5
    /// Failed samples in a row after which the list is unavailable.
    static let failuresUntilUnavailable = 2

    /// The busiest processes, busiest first; `nil` until the first sample.
    private(set) var processes: [ProcessTraffic]?
    /// Whether the last samples worked.
    private(set) var status: SampleStatus = .stale

    @ObservationIgnored private let reader: any NetworkProcessReading
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private let failureLog = FailureTransitionLog(category: "network", subject: "Network processes")

    init(reader: any NetworkProcessReading, pause: Duration = .seconds(1)) {
        self.reader = reader
        self.pause = pause
    }

    /// Whether samples are being taken.
    var isSampling: Bool { loop != nil }

    /// Starts sampling until ``close()``.
    func open() {
        guard loop == nil else { return }
        loop = Task { [weak self, reader, pause] in
            while !Task.isCancelled {
                let result = await Task.detached(priority: .utility) { () -> Result<[ProcessTraffic], any Error> in
                    do {
                        return .success(try await reader.read())
                    } catch {
                        return .failure(error)
                    }
                }.value
                guard !Task.isCancelled else { return }
                self?.record(result)
                try? await Task.sleep(for: pause)
            }
        }
    }

    /// Stops sampling. The last list stays for the next open.
    func close() {
        loop?.cancel()
        loop = nil
    }

    private func record(_ result: Result<[ProcessTraffic], any Error>) {
        switch result {
        case .success(let all):
            failures = 0
            failureLog.recordSuccess()
            processes = NettopParser.top(all, limit: Self.limit)
            status = .ok
        case .failure(let error):
            failures += 1
            failureLog.recordFailure(error)
            status = failures >= Self.failuresUntilUnavailable || processes == nil ? .unavailable : .stale
        }
    }
}
