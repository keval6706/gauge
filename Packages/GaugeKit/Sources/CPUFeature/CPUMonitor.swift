import GaugeCore
import GaugeUI
import SwiftUI

/// Overall and per-core CPU load, plus the busiest processes.
///
/// This is the reference feature: new features copy its layout and naming — module
/// `<Name>Feature`, `Feature`-conforming class `<Name>Monitor`, plus:
/// - `Reader/` turns kernel counters into snapshots (`CPUReading`) and snapshots into
///   load figures (pure functions in `CPULoadCalculator.swift`).
/// - `Model/` holds observable state and updates it once per sampler tick.
/// - `Views/` render that state; they never read the system themselves.
public final class CPUMonitor: Feature {
    /// Stable identifier, `"cpu"`.
    public static let id: FeatureID = "cpu"
    /// User-visible name.
    public static let displayName = LocalizedStringResource("CPU", bundle: .atURL(Bundle.module.bundleURL))
    /// SF Symbol shown in Settings, `"cpu"`.
    public static let symbolName = "cpu"

    /// The feature's observable state.
    let model: CPUModel
    private var subscription: SamplerSubscription?

    /// Creates the feature. Pass a custom `reader` only in tests or previews.
    public init(reader: any CPUReading = SystemCPUReader()) {
        self.model = CPUModel(reader: reader)
    }

    /// CPU counters exist on every supported Mac.
    public var isAvailable: Bool { true }

    /// A single "CPU" item, available in every menu bar style.
    public var menuBarItems: [MenuBarItem] {
        let item = MenuBarItem(
            id: "cpu", title: Self.displayName, defaultEnabled: true,
            supportedStyles: [.value, .graph, .ring, .bar]
        ) { [model] style in
            AnyView(CPUMenuBarLabel(model: model, style: style))
        }
        return [item]
    }

    /// The popover detail view.
    public var detailView: AnyView { AnyView(CPUDetailView(model: model)) }

    /// CPU has no settings of its own.
    public var settingsView: AnyView? { nil }

    /// Samples on every tick of `sampler`, starting right away from a fresh baseline.
    /// Calling it again replaces the previous subscription.
    public func start(sampler: Sampler) {
        model.reset()
        subscription = sampler.subscribe { [weak model] in
            await model?.sample()
        }
        sampleNow()
    }

    /// Stops sampling.
    public func stop() {
        subscription?.cancel()
        subscription = nil
    }

    /// Starts collecting per-process times while the detail view is visible.
    public func detailDidOpen() {
        model.includeProcesses = true
        sampleNow()
    }

    /// Stops collecting per-process times, which are only shown in the detail view.
    public func detailDidClose() {
        model.includeProcesses = false
    }

    /// Takes a sample now instead of waiting up to one interval for the next tick.
    private func sampleNow() {
        Task { [model] in await model.sample() }
    }
}
