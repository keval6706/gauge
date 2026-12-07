import AppKit
import SwiftUI

/// One item in a ``SideMenuController`` menu.
struct SideMenuItem: Identifiable {
    let id: String
    let title: String
    let isEnabled: Bool
    let action: @MainActor () -> Void
}

/// Where the side menu goes: beside the dropdown, level with the hovered row, on screen.
enum SideMenuPlacement {
    /// The space between the dropdown's content and the menu: one point, so the menu
    /// sits right after the bubble's outline without covering it.
    static let gap: CGFloat = 1
    /// The menu's padding around its items, so the first item lines up with the row.
    static let inset: CGFloat = 5

    /// The dropdown's visible bubble in screen coordinates: its window's content view. A
    /// popover's window is larger than the bubble (it includes the shadow and the arrow),
    /// so the window's frame can't be used.
    @MainActor static func visibleFrame(of window: NSWindow) -> CGRect {
        guard let content = window.contentView else { return window.frame }
        return screenRect(of: content)
    }

    /// `view`'s bounds in screen coordinates.
    @MainActor static func screenRect(of view: NSView) -> CGRect {
        guard let window = view.window else { return .zero }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }

    /// The menu's frame in screen coordinates (origin bottom-left, as AppKit uses), beside
    /// `dropdown`, the bubble's visible frame.
    static func frame(menu: CGSize, row: CGRect, dropdown: CGRect, screen: CGRect) -> CGRect {
        let right = dropdown.maxX + gap
        let left = right + menu.width <= screen.maxX ? right : dropdown.minX - gap - menu.width
        let top = min(row.maxY + inset, screen.maxY)
        let bottom = max(top - menu.height, screen.minY)
        return CGRect(origin: CGPoint(x: left, y: bottom), size: menu)
    }
}

/// After Esc closes the menu, it stays closed until the pointer leaves the row, as a
/// native submenu does; closing it can make the row report the pointer entering again.
struct SideMenuReopenGate {
    private(set) var allowsShow = true

    mutating func escaped() { allowsShow = false }
    mutating func rowExited() { allowsShow = true }
}

/// A small menu shown beside the dropdown after the pointer rests on a row, like a
/// submenu: it opens after ``showDelay``, and closes when the pointer has left both the
/// row and the menu for ``graceDelay``, after an item is chosen, or when the dropdown
/// closes (it is a child window of the dropdown's window).
///
/// It is a borderless, non-activating panel that never becomes key, so the dropdown keeps
/// its key status and stays open.
@MainActor
final class SideMenuController {
    static let showDelay: Duration = .milliseconds(300)
    static let graceDelay: Duration = .milliseconds(250)

    /// Called when the menu appears or disappears, so the row can keep its highlight.
    var onVisibilityChange: ((Bool) -> Void)?

    private var panel: NSPanel?
    private weak var anchor: NSView?
    private var items: [SideMenuItem] = []
    private var isRowHovered = false
    private var isMenuHovered = false
    private var pending: Task<Void, Never>?
    private var keyMonitor: Any?
    private var reopenGate = SideMenuReopenGate()

    var isVisible: Bool { panel != nil }

    /// The pointer entered or left the row, whose tracking view is `anchor`.
    func rowHovered(_ hovering: Bool, anchor: NSView, items: [SideMenuItem]) {
        isRowHovered = hovering
        self.anchor = anchor
        if hovering {
            self.items = items
            if !isVisible && reopenGate.allowsShow { schedule(after: Self.showDelay) { $0.show() } }
        } else {
            reopenGate.rowExited()
            scheduleHideIfLeft()
        }
    }

    /// Whether a key press is the side menu's own: Esc while it shows, so the first Esc
    /// closes it and the next reaches the dropdown, as with nested menus.
    static func consumesKey(_ keyCode: UInt16, menuVisible: Bool) -> Bool {
        menuVisible && keyCode == escapeKeyCode
    }

    private static let escapeKeyCode: UInt16 = 53

    /// Handles a key press in the app; returns whether the menu used it.
    func handleKeyDown(keyCode: UInt16) -> Bool {
        guard Self.consumesKey(keyCode, menuVisible: isVisible) else { return false }
        dismiss()
        reopenGate.escaped()
        return true
    }

    /// Closes the menu at once.
    func dismiss() {
        pending?.cancel()
        pending = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        self.panel = nil
        isMenuHovered = false
        onVisibilityChange?(false)
    }

    private func menuHovered(_ hovering: Bool) {
        isMenuHovered = hovering
        if hovering {
            pending?.cancel()
        } else {
            scheduleHideIfLeft()
        }
    }

    private func scheduleHideIfLeft() {
        if isVisible {
            schedule(after: Self.graceDelay) { controller in
                if !controller.isRowHovered && !controller.isMenuHovered { controller.dismiss() }
            }
        } else {
            pending?.cancel()
        }
    }

    private func schedule(after delay: Duration, _ work: @escaping @MainActor (SideMenuController) -> Void) {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            work(self)
        }
    }

    private func show() {
        guard isRowHovered, let anchor, let window = anchor.window, let screen = window.screen else { return }
        let content = SideMenuView(items: items) { [weak self] item in
            item.action()
            self?.dismiss()
        } onHover: { [weak self] hovering in
            self?.menuHovered(hovering)
        }
        let host = FirstMouseHostingView(rootView: content)
        let size = host.fittingSize
        let row = SideMenuPlacement.screenRect(of: anchor)
        let dropdown = SideMenuPlacement.visibleFrame(of: window)
        let frame = SideMenuPlacement.frame(
            menu: size, row: row, dropdown: dropdown, screen: screen.visibleFrame)
        let panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.becomesKeyOnlyIfNeeded = true
        panel.contentView = host
        window.addChildWindow(panel, ordered: .above)
        panel.orderFront(nil)
        self.panel = panel
        // The panel never becomes key, so the dropdown keeps the keyboard; catch Esc here
        // before it reaches the dropdown.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let used = MainActor.assumeIsolated { self?.handleKeyDown(keyCode: keyCode) == true }
            return used ? nil : event
        }
        onVisibilityChange?(true)
    }
}

/// A hosting view that takes the first click, so a menu item works without first
/// activating its (non-activating) panel.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The menu's look: the system menu material and font, an accent highlight on hover.
private struct SideMenuView: View {
    let items: [SideMenuItem]
    let onChoose: (SideMenuItem) -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                SideMenuRow(item: item) { onChoose(item) }
            }
        }
        .padding(SideMenuPlacement.inset)
        .fixedSize()
        .background(MenuMaterial())
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .background { HoverTracker { hovering, _ in onHover(hovering) } }
    }
}

private struct SideMenuRow: View {
    let item: SideMenuItem
    let onChoose: () -> Void

    @State private var isHovering = false

    private var isHighlighted: Bool { isHovering && item.isEnabled }

    var body: some View {
        Button(action: onChoose) {
            Text(verbatim: item.title)
                .font(.system(size: NSFont.menuFont(ofSize: 0).pointSize))
                .foregroundStyle(item.isEnabled ? (isHighlighted ? Color.white : Color.primary) : Color.secondary)
                .padding(.horizontal, 9)
                .frame(minWidth: 120, minHeight: 22, alignment: .leading)
                .background {
                    if isHighlighted {
                        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.accentColor)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!item.isEnabled)
        .background { HoverTracker { hovering, _ in isHovering = hovering } }
    }
}

/// The material NSMenu draws behind its items.
private struct MenuMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.state = .active
        view.blendingMode = .behindWindow
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
