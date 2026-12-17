import AppKit
import ApplicationServices
import OSLog

/// Keeps the list of windows ready in the background, so the switcher opens at once, and
/// remembers the order windows were used in.
@MainActor
final class WindowInventory {
    /// The latest list.
    private(set) var snapshot = WindowSnapshot.empty
    private(set) var history = UseHistory()
    /// Called after each new list.
    var onUpdate: (() -> Void)?

    private let queue = DispatchQueue(label: "io.github.gauge.switcher.inventory", qos: .userInitiated)
    private var isRunning = false
    private var isListing = false
    private var needsAnotherList = false
    private var pendingRefresh: DispatchWorkItem?
    private var waiters: [() -> Void] = []
    private var observers: [NSObjectProtocol] = []
    private let appWatch = AppWindowWatch()

    /// How long events are gathered before the list is read again.
    static let coalescing: TimeInterval = 0.15

    func start() {
        guard !isRunning else { return }
        isRunning = true
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification,
        ]
        for name in names {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    let pid = Self.pid(note)
                    let name = note.name
                    MainActor.assumeIsolated { self?.workspaceChanged(name, pid: pid) }
                })
        }
        let activation = NSWorkspace.didActivateApplicationNotification
        observers.append(
            center.addObserver(forName: activation, object: nil, queue: .main) { [weak self] note in
                let pid = Self.pid(note)
                MainActor.assumeIsolated { if let pid { self?.activated(pid) } }
            })
        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleRefresh() }
            })
        appWatch.onWindowsChanged = { [weak self] in self?.scheduleRefresh() }
        appWatch.onFocusChanged = { [weak self] pid, window in self?.focused(window: window, pid: pid) }
        appWatch.watch(NSWorkspace.shared.runningApplications)
        if let front = NSWorkspace.shared.frontmostApplication { history.recordApp(front.processIdentifier) }
        refresh()
    }

    func stop() {
        isRunning = false
        for observer in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        appWatch.stopAll()
        pendingRefresh?.cancel()
        history = UseHistory()
        snapshot = .empty
    }

    /// Records a switch made with the switcher.
    func recordSwitch(to target: SwitcherWindow, from source: SwitcherWindow?) {
        history.recordSwitch(to: target, from: source)
    }

    /// Forgets a window that was closed.
    func forget(window: CGWindowID) {
        history.remove(window: window)
    }

    /// Reads the list again soon, gathering events that arrive together.
    func scheduleRefresh() {
        guard isRunning else { return }
        pendingRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        pendingRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.coalescing, execute: work)
    }

    /// Reads the list now; `then` runs once a list newer than this call is in.
    func refresh(then: (() -> Void)? = nil) {
        if let then { waiters.append(then) }
        guard isRunning else {
            runWaiters()
            return
        }
        guard !isListing else {
            needsAnotherList = true
            return
        }
        isListing = true
        let apps = Self.listedApps()
        let ownWindows = Self.ownWindows()
        let screens = NSScreen.screens.map(\.frame)
        let ownPID = ProcessInfo.processInfo.processIdentifier
        queue.async { [weak self] in
            let snapshot = WindowLister.list(apps: apps, ownPID: ownPID, ownWindows: ownWindows, screens: screens)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.finish(snapshot, running: apps.map(\.app.pid)) }
            }
        }
    }

    private func finish(_ snapshot: WindowSnapshot, running: [pid_t]) {
        isListing = false
        guard isRunning else { return }
        self.snapshot = snapshot
        history.reconcile(existingWindows: snapshot.existing, frontToBack: snapshot.frontToBack, runningApps: running)
        if needsAnotherList {
            needsAnotherList = false
            refresh()
        } else {
            runWaiters()
        }
        onUpdate?()
    }

    private func runWaiters() {
        let waiting = waiters
        waiters.removeAll()
        for waiter in waiting { waiter() }
    }

    /// The process id of the app a workspace notification is about.
    private nonisolated static func pid(_ note: Notification) -> pid_t? {
        (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
    }

    private func workspaceChanged(_ name: Notification.Name, pid: pid_t?) {
        if let pid {
            if name == NSWorkspace.didLaunchApplicationNotification,
                let app = NSRunningApplication(processIdentifier: pid)
            {
                appWatch.watch([app])
            }
            if name == NSWorkspace.didTerminateApplicationNotification {
                appWatch.stop(pid)
                history.remove(app: pid)
            }
        }
        scheduleRefresh()
    }

    private func activated(_ pid: pid_t) {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return }
        history.recordApp(pid)
        queue.async { [weak self] in
            let window = AXWindows.focusedWindow(of: pid)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let window { self?.focused(window: window, pid: pid) }
                }
            }
        }
        scheduleRefresh()
    }

    private func focused(window: CGWindowID, pid: pid_t) {
        // Only the app in front counts: a Dock click focuses every window of an app in turn,
        // and the last one focused is the one left in front.
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
        history.recordFocus(window: window, pid: pid)
    }

    private static func listedApps() -> [ListedApp] {
        NSWorkspace.shared.runningApplications.filter { !$0.isTerminated && $0.processIdentifier > 0 }.map { app in
            ListedApp(
                app: SwitcherApp(
                    pid: app.processIdentifier, bundleID: app.bundleIdentifier, name: app.localizedName ?? "",
                    bundleURL: app.bundleURL, isHidden: app.isHidden),
                isRegular: app.activationPolicy == .regular, bundlePath: app.bundleURL?.standardizedFileURL.path)
        }
    }

    /// This app's own titled windows a person can switch to, such as Settings.
    private static func ownWindows() -> [CGWindowID: String] {
        var windows: [CGWindowID: String] = [:]
        for window in NSApp.windows
        where window.canBecomeKey && (window.isVisible || window.isMiniaturized) && window.styleMask.contains(.titled) {
            if let id = OwnWindows.id(of: window) { windows[id] = window.title }
        }
        return windows
    }
}
