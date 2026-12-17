import AppKit
import Carbon.HIToolbox

/// Goes to the Space a window is parked on. Bringing the window forward usually takes macOS
/// there by itself; when it doesn't, this presses the person's own "Move left/right a space"
/// shortcuts until the window's Space shows, then focuses the window.
@MainActor
final class SpaceHop {
    /// How often arrival is checked, and how long one move may take.
    static let pollInterval: TimeInterval = 0.05
    static let moveTimeout: TimeInterval = 1.2
    /// The most Spaces stepped across.
    static let maximumSteps = 16
    /// When the window is focused again after arriving.
    static let arrivalPulses: [TimeInterval] = [0.15, 0.45]

    /// macOS's numbers for "Move left a space" and "Move right a space".
    private static let moveLeft: Int32 = 79
    private static let moveRight: Int32 = 81

    private var generation = 0

    func cancel() { generation += 1 }

    /// Hops to `windowID`'s Space; `focus` brings the window forward.
    func start(windowID: CGWindowID, entry: SwitcherWindow, focus: @escaping () -> Void) {
        generation += 1
        let current = generation
        focus()
        wait(for: windowID, generation: current) { [weak self] arrived in
            guard let self, self.generation == current else { return }
            if arrived {
                self.focusOnArrival(focus, generation: current)
            } else {
                self.step(toward: windowID, presses: 0, generation: current, focus: focus)
            }
        }
    }

    private func step(toward windowID: CGWindowID, presses: Int, generation: Int, focus: @escaping () -> Void) {
        guard presses < Self.maximumSteps,
            let topology = SpaceTopology(managedDisplaySpaces: WindowServer.managedDisplaySpaces()),
            let space = WindowServer.spaces(of: windowID)?.first,
            let steps = topology.steps(to: space),
            Self.press(steps < 0 ? Self.moveLeft : Self.moveRight)
        else {
            focusOnArrival(focus, generation: generation)
            return
        }
        wait(for: windowID, generation: generation) { [weak self] arrived in
            guard let self, self.generation == generation else { return }
            if arrived || abs(steps) == 1 {
                self.focusOnArrival(focus, generation: generation)
            } else {
                self.step(toward: windowID, presses: presses + 1, generation: generation, focus: focus)
            }
        }
    }

    private func focusOnArrival(_ focus: @escaping () -> Void, generation: Int) {
        for delay in Self.arrivalPulses {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard self?.generation == generation else { return }
                focus()
            }
        }
    }

    /// Calls `done` with true once the window's Space shows, or false after the timeout.
    private func wait(for windowID: CGWindowID, generation: Int, started: Date = .now, done: @escaping (Bool) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pollInterval) { [weak self] in
            guard let self, self.generation == generation else { return }
            if Self.isShowing(windowID) {
                done(true)
            } else if Date.now.timeIntervalSince(started) >= Self.moveTimeout {
                done(false)
            } else {
                self.wait(for: windowID, generation: generation, started: started, done: done)
            }
        }
    }

    private static func isShowing(_ windowID: CGWindowID) -> Bool {
        guard let topology = SpaceTopology(managedDisplaySpaces: WindowServer.managedDisplaySpaces()),
            let spaces = WindowServer.spaces(of: windowID)
        else { return true }
        return !topology.isOnHiddenSpace(spaces)
    }

    /// Presses a macOS keyboard shortcut by its number, if it's turned on.
    private static func press(_ hotKey: Int32) -> Bool {
        guard WindowServer.isSymbolicHotKeyEnabled(hotKey) == true,
            let value = WindowServer.symbolicHotKey(hotKey),
            let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: value.keyCode, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: value.keyCode, keyDown: false)
        else { return false }
        let flags = flags(carbon: value.modifiers)
        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }

    /// Event flags for Carbon-style modifiers as macOS stores its shortcuts.
    static func flags(carbon: UInt32) -> CGEventFlags {
        var flags: CGEventFlags = []
        if carbon & 0x2_0000 != 0 { flags.insert(.maskShift) }
        if carbon & 0x4_0000 != 0 { flags.insert(.maskControl) }
        if carbon & 0x8_0000 != 0 { flags.insert(.maskAlternate) }
        if carbon & 0x10_0000 != 0 { flags.insert(.maskCommand) }
        if carbon & 0x80_0000 != 0 { flags.insert(.maskSecondaryFn) }
        return flags
    }
}
