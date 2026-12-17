import CoreGraphics
import Foundation

/// The Spaces of every display: which ones show now and which are fullscreen apps.
struct SpaceTopology: Equatable, Sendable {
    /// One display's Spaces, left to right.
    struct Display: Equatable, Sendable {
        let identifier: String
        let spaces: [UInt64]
        let current: UInt64?
    }

    let displays: [Display]
    /// The Spaces showing now, one per display.
    let visible: Set<UInt64>
    /// The Spaces that hold a fullscreen app.
    let fullscreen: Set<UInt64>

    /// The window server's fullscreen Space type.
    private static let fullscreenType = 4

    /// Reads the window server's description of each display's Spaces; nil when it is missing.
    init?(managedDisplaySpaces list: [[String: Any]]?) {
        guard let list, !list.isEmpty else { return nil }
        var displays: [Display] = []
        var visible: Set<UInt64> = []
        var fullscreen: Set<UInt64> = []
        for entry in list {
            let spaces = (entry["Spaces"] as? [[String: Any]]) ?? []
            var ids: [UInt64] = []
            for space in spaces {
                guard let id = Self.id(space) else { continue }
                ids.append(id)
                if (space["type"] as? NSNumber)?.intValue == Self.fullscreenType { fullscreen.insert(id) }
            }
            let current = (entry["Current Space"] as? [String: Any]).flatMap(Self.id)
            if let current { visible.insert(current) }
            let identifier = entry["Display Identifier"] as? String ?? ""
            displays.append(Display(identifier: identifier, spaces: ids, current: current))
        }
        self.displays = displays
        self.visible = visible
        self.fullscreen = fullscreen
    }

    private static func id(_ space: [String: Any]) -> UInt64? {
        (space["id64"] as? NSNumber)?.uint64Value ?? (space["ManagedSpaceID"] as? NSNumber)?.uint64Value
    }

    /// Whether a window on `spaces` is parked on a Space that isn't showing. A window on no
    /// Space at all is a leftover surface, not a parked one.
    func isOnHiddenSpace(_ spaces: [UInt64]) -> Bool {
        !spaces.isEmpty && !visible.isEmpty && visible.isDisjoint(with: spaces)
    }

    /// Whether a window on `spaces` is on a fullscreen app's Space.
    func isOnFullscreenSpace(_ spaces: [UInt64]) -> Bool {
        !fullscreen.isDisjoint(with: spaces)
    }

    /// How many Spaces to move, and which way (negative is left), to reach `space` from the
    /// Space showing on its display; nil when it shows already, is unknown or is too far.
    func steps(to space: UInt64, limit: Int = 16) -> Int? {
        guard let display = displays.first(where: { $0.spaces.contains(space) }),
            let current = display.current, current != space,
            let from = display.spaces.firstIndex(of: current), let target = display.spaces.firstIndex(of: space)
        else { return nil }
        let steps = target - from
        return abs(steps) <= limit ? steps : nil
    }
}
