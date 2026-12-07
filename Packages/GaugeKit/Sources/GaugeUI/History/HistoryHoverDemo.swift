#if DEBUG
    import AppKit
    import GaugeCore
    import SwiftUI

    // A scripted hover, for screenshots where nothing can move the pointer (DEBUG builds only).
    //
    // `-history.hoverDemo <feature id>` (with the app opening that feature's dropdown) shows the
    // feature's history popover as a hover on its graph would, a second after the graph appears.
    // Distributed notifications drive the rest: `gauge.historyDemo.range` (object: hour, day, week
    // or month), `gauge.historyDemo.leave`, `gauge.historyDemo.enter` and `gauge.historyDemo.esc`.

    /// The launch argument naming the feature whose graph to hover.
    public enum HistoryHoverDemo {
        /// The defaults key of the launch argument.
        public static let key = "history.hoverDemo"

        /// The feature to hover, if the launch argument is set.
        public static var feature: FeatureID? {
            UserDefaults.standard.string(forKey: key).map(FeatureID.init(rawValue:))
        }

        static func range(named name: String) -> HistoryRange? {
            ["hour": .hour, "day": .day, "week": .week, "month": .month][name]
        }
    }

    /// Plays the scripted hover on the graph of `feature` when the launch argument names it.
    struct HistoryHoverDemoAnchor: NSViewRepresentable {
        let feature: FeatureID
        let popover: HistoryHoverPopover
        let action: ShowHistoryOnHoverAction

        func makeNSView(context: Context) -> AnchorView {
            AnchorView(feature: feature, popover: popover, action: action)
        }

        func updateNSView(_ view: AnchorView, context: Context) {}

        final class AnchorView: NSView {
            private let feature: FeatureID
            private let popover: HistoryHoverPopover
            private let action: ShowHistoryOnHoverAction
            private var observers: [any NSObjectProtocol] = []

            init(feature: FeatureID, popover: HistoryHoverPopover, action: ShowHistoryOnHoverAction) {
                self.feature = feature
                self.popover = popover
                self.action = action
                super.init(frame: .zero)
            }

            @available(*, unavailable)
            required init?(coder: NSCoder) {
                fatalError("init(coder:) is not supported")
            }

            isolated deinit {
                let center = DistributedNotificationCenter.default()
                observers.forEach(center.removeObserver)
            }

            override func hitTest(_ point: NSPoint) -> NSView? { nil }

            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                guard window != nil, observers.isEmpty, HistoryHoverDemo.feature == feature else { return }
                observe()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.hover(true) }
            }

            private func hover(_ hovering: Bool) {
                popover.anchorHovered(hovering, anchor: self, action: action)
            }

            private func observe() {
                let center = DistributedNotificationCenter.default()
                let selection = action.selection
                func on(_ name: String, _ work: @escaping @MainActor (Notification) -> Void) -> any NSObjectProtocol {
                    center.addObserver(forName: .init("gauge.historyDemo.\(name)"), object: nil, queue: .main) { note in
                        nonisolated(unsafe) let note = note
                        MainActor.assumeIsolated { work(note) }
                    }
                }
                observers = [
                    on("range") { note in
                        if let range = HistoryHoverDemo.range(named: note.object as? String ?? "") {
                            selection.range = range
                        }
                    },
                    on("leave") { [weak self] _ in self?.hover(false) },
                    on("enter") { [weak self] _ in self?.hover(true) },
                    on("esc") { [weak self] _ in self?.postEscape() },
                ]
            }

            private func postEscape() {
                let event = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window?.windowNumber ?? 0, context: nil, characters: "\u{1b}",
                    charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)
                if let event { NSApp.postEvent(event, atStart: false) }
            }
        }
    }
#endif
