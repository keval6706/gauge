import AppKit

extension AppSwitcher {
    /// Closes the window of `entry` and takes it off the list once it's gone. The switcher
    /// stays open.
    func close(_ entry: SwitcherWindow?) {
        guard let entry, entry.windowID != nil, var session else {
            NSSound.beep()
            return
        }
        session.closing.insert(entry.id)
        self.session = session
        WindowCloser.close(entry) { [weak self] pressed in
            guard let self else { return }
            if pressed {
                self.confirmGone(entry, attempt: 0)
            } else {
                NSSound.beep()
                self.session?.closing.remove(entry.id)
            }
        }
    }

    /// Checks the window is gone: soon after the press, then twice more, before showing it
    /// again (an app asking to save keeps it open).
    private func confirmGone(_ entry: SwitcherWindow, attempt: Int) {
        let delay = attempt == 0 ? WindowCloser.firstCheck : WindowCloser.laterChecks
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.inventory.refresh { [weak self] in
                guard let self, var session = self.session else { return }
                let gone = entry.windowID.map { !self.inventory.snapshot.existing.contains($0) } ?? true
                if gone {
                    if let window = entry.windowID { self.inventory.forget(window: window) }
                    session.closing.remove(entry.id)
                    session.remove { $0.id == entry.id }
                    self.session = session
                    if session.shown.isEmpty { self.cancelSession() }
                } else if attempt < 2 {
                    self.confirmGone(entry, attempt: attempt + 1)
                } else {
                    session.closing.remove(entry.id)
                    self.session = session
                }
            }
        }
    }

    /// Quits the app of `entry` and takes its entries off the list once it has quit.
    func quit(_ entry: SwitcherWindow?) {
        guard let entry, var session else { return }
        let ids = session.shown.filter { $0.pid == entry.pid }.map(\.id)
        session.closing.formUnion(ids)
        self.session = session
        WindowCloser.quit(entry) { [weak self] quit in
            guard let self, var session = self.session else { return }
            session.closing.subtract(ids)
            if quit { session.remove { $0.pid == entry.pid } } else { NSSound.beep() }
            self.session = session
            if session.shown.isEmpty { self.cancelSession() }
        }
    }

    // MARK: - Building the list

    /// The settings that shape the list.
    func sessionOptions() -> SessionOptions {
        SessionOptions(
            oneEntryPerApp: preferences.oneEntryPerApp, showsFullscreen: preferences.showsFullscreen,
            minimizedPlacement: preferences.minimizedPlacement,
            hiddenAppsLikeMinimized: preferences.hiddenAppsLikeMinimized,
            windowlessApps: preferences.effectiveWindowlessApps, currentDesktopOnly: preferences.currentDesktopOnly,
            appRules: preferences.appRules)
    }

    /// The window in front: the most recently focused listed window of the app in front.
    func source(front: pid_t?, in snapshot: WindowSnapshot) -> SessionSource {
        guard let front else { return SessionSource(pid: nil, windowID: nil) }
        let windows = Set(snapshot.entries.filter { $0.pid == front }.compactMap(\.windowID))
        let window = inventory.history.windows.first { windows.contains($0) }
        return SessionSource(pid: front, windowID: window)
    }

    /// The current entries for an open session, rebuilt with its scope from the latest list.
    func freshEntries(for session: SessionState) -> [SwitcherWindow] {
        let snapshot = inventory.snapshot
        var options = sessionOptions()
        if preferences.currentDisplayOnly, let screen = panel.screen { options.display = Self.globalFrame(screen) }
        let source = SessionSource(pid: session.source?.pid, windowID: session.source?.windowID)
        return SessionList.make(
            from: snapshot.entries, request: SessionRequest(scope: session.scope, source: source), options: options,
            history: inventory.history, frontToBack: snapshot.frontToBack
        ).entries
    }

    func scopeShortcut(_ scope: SessionScope) -> SwitcherShortcut {
        switch scope {
        case .allApps: preferences.appsShortcut
        case .frontApp: preferences.windowsShortcut
        case .allWindows: preferences.allWindowsShortcut
        }
    }

    // MARK: - Screens

    /// The screen the panel shows on, as the settings say.
    func placementScreen(source: SwitcherWindow?) -> NSScreen? {
        let pointer = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
        switch preferences.placement {
        case .pointer:
            return pointer ?? NSScreen.main
        case .menuBar:
            return NSScreen.screens.first ?? pointer
        case .activeWindow:
            guard let frame = source?.frame, frame.width > 0 else { return pointer ?? NSScreen.main }
            return NSScreen.screens.max { lhs, rhs in
                Self.overlap(frame, Self.globalFrame(lhs)) < Self.overlap(frame, Self.globalFrame(rhs))
            } ?? pointer
        }
    }

    /// A screen's frame in window server coordinates (top-left origin), as windows report it.
    static func globalFrame(_ screen: NSScreen) -> CGRect {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return screen.frame
        }
        return CGDisplayBounds(number.uint32Value)
    }

    private static func overlap(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
        let shared = lhs.intersection(rhs)
        return shared.isNull ? 0 : shared.width * shared.height
    }
}
