import GaugeCore
import Observation

/// Keeps the public address current while the feature runs with "Show public IP address" on,
/// whether or not the dropdown is open, so the country flag item has something to show.
///
/// It looks both families up when it becomes active, then every ``interval`` and, after a
/// network change, once ``debounce`` has passed with no further change. When a round of
/// lookups finds no address at all, the next one waits ``initialBackoff``, doubling after
/// each failure up to ``maximumBackoff``; a success goes back to ``interval``. Turning it
/// off cancels the timers and any lookup in flight and forgets the answers. It raises
/// ``NetworkEvent/publicAddressChanged(_:_:)`` when an address differs from the last one
/// found, never for the first.
@MainActor
@Observable
final class PublicAddressRefresher {
    /// How often the address is asked while nothing changes.
    static let interval: Duration = .seconds(600)
    /// How long the network must stay unchanged before it is asked after a change.
    static let debounce: Duration = .seconds(2)
    /// The wait after the first failed round.
    static let initialBackoff: Duration = .seconds(30)
    /// The longest wait after failed rounds.
    static let maximumBackoff: Duration = .seconds(1_800)

    /// The country of the last address found (IPv4's, else IPv6's), as an ISO code; `nil`
    /// while off or when the service doesn't say.
    private(set) var countryCode: String?

    /// Called when ``countryCode`` appears or goes away, so the flag item is shown or hidden.
    @ObservationIgnored var onCountryPresenceChange: (@MainActor () -> Void)?

    @ObservationIgnored private let model: PublicAddressModel
    @ObservationIgnored private let scheduler: any RefreshScheduling
    @ObservationIgnored private let events: NetworkEvents
    @ObservationIgnored private var subscription: NetworkEvents.Subscription?
    @ObservationIgnored private(set) var isActive = false
    @ObservationIgnored private var timer: (any ScheduledWork)?
    @ObservationIgnored private var pendingChange: (any ScheduledWork)?
    @ObservationIgnored private var changedAt: ContinuousClock.Instant?
    @ObservationIgnored private(set) var nextBackoff = initialBackoff
    @ObservationIgnored private var lastAddresses: [IPFamily: String] = [:]
    @ObservationIgnored private let logger = Log.logger(category: "network")

    init(model: PublicAddressModel, scheduler: any RefreshScheduling, events: NetworkEvents) {
        self.model = model
        self.scheduler = scheduler
        self.events = events
        model.onLookupsFinished = { [weak self] in self?.lookupsDidFinish() }
        subscription = events.subscribe { [weak self] event in self?.networkDidChange(event) }
    }

    /// Starts or stops refreshing. Starting looks up at once; stopping forgets everything.
    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        if active {
            model.refreshNow()
        } else {
            cancelTimers()
            model.reset()
            lastAddresses = [:]
            nextBackoff = Self.initialBackoff
            setCountry(nil)
        }
    }

    /// Switches to another service: forgets the old answers and asks the new one at once.
    func use(_ provider: any PublicAddressProviding) {
        cancelTimers()
        model.use(provider)
        lastAddresses = [:]
        nextBackoff = Self.initialBackoff
        setCountry(nil)
        if isActive { model.refreshNow() }
    }

    private func networkDidChange(_ event: NetworkEvent) {
        guard isActive else { return }
        switch event {
        case .publicAddressChanged, .internetStatusChanged(isOnline: false): return
        default: break
        }
        changedAt = scheduler.now
        pendingChange?.cancel()
        pendingChange = scheduler.schedule(after: Self.debounce) { [weak self] in self?.debounceDidEnd() }
    }

    /// Asks again unless a lookup has started since the change (the dropdown's own).
    private func debounceDidEnd() {
        pendingChange = nil
        guard isActive, let changedAt else { return }
        if let started = model.lastStartedAt, started >= changedAt { return }
        timer?.cancel()
        model.refreshNow()
    }

    private func lookupsDidFinish() {
        guard isActive else { return }
        let answers = IPFamily.allCases.compactMap { family -> PublicAddressInfo? in
            (family == .ipv4 ? model.ipv4 : model.ipv6).info
        }
        let delay: Duration
        if answers.isEmpty {
            delay = nextBackoff
            nextBackoff = min(nextBackoff * 2, Self.maximumBackoff)
            logger.info("No public address found; asking again in \(delay, privacy: .public)")
        } else {
            delay = Self.interval
            nextBackoff = Self.initialBackoff
            record(answers)
        }
        timer?.cancel()
        timer = scheduler.schedule(after: delay) { [weak self] in
            guard let self, self.isActive else { return }
            self.timer = nil
            self.model.refreshNow()
        }
    }

    /// Raises a change event per family whose address moved, and keeps the country.
    private func record(_ answers: [PublicAddressInfo]) {
        for info in answers {
            if let previous = lastAddresses[info.family], previous != info.address {
                events.publish(.publicAddressChanged(info.family, info.address))
            }
            lastAddresses[info.family] = info.address
        }
        setCountry(answers.first?.countryCode)
    }

    private func setCountry(_ code: String?) {
        guard code != countryCode else { return }
        let presenceChanged = (code == nil) != (countryCode == nil)
        countryCode = code
        if presenceChanged { onCountryPresenceChange?() }
    }

    private func cancelTimers() {
        timer?.cancel()
        timer = nil
        pendingChange?.cancel()
        pendingChange = nil
        changedAt = nil
    }
}
