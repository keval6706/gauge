import GaugeUI

/// Tells the features of the open Combined dropdown that their dropdown is open, as a module's
/// own dropdown does, so each samples what its block needs (top processes and so on).
///
/// While monitoring is paused the dropdown opens on the last values and no feature is told.
/// When a module's name is clicked, its full dropdown replaces the Combined one: the other
/// features are told their dropdown closed.
@MainActor
final class CombinedDropdownLifecycle {
    /// The features told `detailDidOpen()` and not yet `detailDidClose()`, top to bottom.
    private(set) var openFeatures: [any Feature] = []

    /// The Combined dropdown opened showing `features`.
    func open(_ features: [any Feature], isPaused: Bool) {
        close()
        guard !isPaused else { return }
        openFeatures = features
        for feature in features { feature.detailDidOpen() }
    }

    /// `feature`'s full dropdown replaced the Combined one: the others are closed, and
    /// `feature` is told it is open if it wasn't (and monitoring isn't paused).
    func focus(on feature: any Feature, isPaused: Bool) {
        let others = openFeatures.filter { $0 !== feature }
        let wasOpen = others.count != openFeatures.count
        openFeatures = []
        for other in others { other.detailDidClose() }
        if wasOpen {
            openFeatures = [feature]
        } else if !isPaused {
            openFeatures = [feature]
            feature.detailDidOpen()
        }
    }

    /// The dropdown closed: every feature still open is told.
    func close() {
        let open = openFeatures
        openFeatures = []
        for feature in open { feature.detailDidClose() }
    }
}
