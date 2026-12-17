import AppKit
import SwiftUI

/// The switcher's floating panel: it never takes focus from the app in front, shows on every
/// Space and over fullscreen apps, and sizes itself to its entries.
@MainActor
final class SwitcherPanel {
    private let window: NSPanel
    private let hosting: NSHostingView<SwitcherRootView>
    /// The screen the panel last showed on.
    private(set) var screen: NSScreen?
    /// The entry under the pointer, for a middle click.
    var hoveredEntry: SwitcherWindow?
    private let layoutModel = PanelLayout()

    init(switcher: AppSwitcher) {
        hosting = NSHostingView(rootView: SwitcherRootView(switcher: switcher, layout: layoutModel))
        hosting.sizingOptions = [.intrinsicContentSize]
        window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.level = .statusBar
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.animationBehavior = .none
        window.contentView = hosting
        layoutModel.onResize = { [weak self] in self?.recenter() }
    }

    /// Shows the panel centred on `screen`.
    func show(on screen: NSScreen?) {
        let screen = screen ?? NSScreen.main
        self.screen = screen
        layoutModel.visibleFrame = screen?.visibleFrame ?? .zero
        hosting.layoutSubtreeIfNeeded()
        recenter()
        window.orderFrontRegardless()
    }

    func hide() {
        window.orderOut(nil)
        hoveredEntry = nil
    }

    /// Whether a point, in window server coordinates (top-left origin), is on the panel.
    func contains(globalPoint point: CGPoint) -> Bool {
        guard window.isVisible, let main = NSScreen.screens.first else { return false }
        let flipped = CGPoint(x: point.x, y: main.frame.maxY - point.y)
        return window.frame.contains(flipped)
    }

    /// Sizes the panel to its content and centres it on its screen's visible area.
    private func recenter() {
        guard let visible = screen?.visibleFrame else { return }
        let size = hosting.fittingSize
        let origin = CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        window.setFrame(CGRect(origin: origin, size: size).integral, display: true)
    }
}

/// What the panel's views need to know about the screen it shows on.
@MainActor
@Observable
final class PanelLayout {
    var visibleFrame: CGRect = .zero {
        didSet { if visibleFrame != oldValue { onResize?() } }
    }
    /// The size the content last took; the panel follows it.
    @ObservationIgnored var contentSize: CGSize = .zero {
        didSet { if contentSize != oldValue { onResize?() } }
    }
    @ObservationIgnored var onResize: (() -> Void)?
}
