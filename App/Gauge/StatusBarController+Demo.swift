import AppKit
import GaugeUI

#if DEBUG
    extension StatusBarController {
        /// `-history.hoverDemo <feature id>` (DEBUG builds only) opens that feature's dropdown
        /// shortly after launch, where its graph plays a scripted hover (``HistoryHoverDemo``).
        /// `-dropdown.demoItem <item id>` opens that menu bar item's dropdown instead, for a
        /// feature whose items open different dropdowns, with or without the hover.
        func runHistoryHoverDemoIfAsked() {
            let itemID = UserDefaults.standard.string(forKey: "dropdown.demoItem")
            let feature = HistoryHoverDemo.feature
            guard !didRunHistoryHoverDemo, itemID != nil || feature != nil else { return }
            didRunHistoryHoverDemo = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self else { return }
                let entry =
                    itemID.flatMap { self.entries[$0] }
                    ?? self.entries.values.first { type(of: $0.feature).id == feature }
                guard let button = entry?.statusItem.button else { return }
                self.togglePopover(button)
            }
        }
    }
#endif
