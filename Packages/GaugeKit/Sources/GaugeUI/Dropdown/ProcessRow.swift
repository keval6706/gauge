import AppKit
import SwiftUI

/// Remembers each process's icon so ticks and scrolling don't query AppKit again.
///
/// Call ``retain(pids:)`` with the pids of the latest process list so entries for exited
/// processes are dropped. As a backstop the cache empties itself once it holds `limit` icons.
@MainActor
public final class ProcessIconCache {
    /// The cache used by ``ProcessRow``.
    public static let shared = ProcessIconCache()

    private let limit: Int
    private var icons: [Int32: NSImage] = [:]
    private lazy var genericIcon = NSWorkspace.shared.icon(for: .unixExecutable)

    /// Creates an empty cache that holds at most `limit` icons.
    public init(limit: Int = 256) {
        self.limit = max(limit, 1)
    }

    /// The number of cached icons.
    var count: Int { icons.count }

    /// The app's icon for `pid`, or the shared generic executable icon for daemons and exited processes.
    public func icon(for pid: Int32) -> NSImage {
        if let cached = icons[pid] {
            return cached
        }
        if icons.count >= limit {
            icons.removeAll(keepingCapacity: true)
        }
        let icon = NSRunningApplication(processIdentifier: pid)?.icon ?? genericIcon
        icons[pid] = icon
        return icon
    }

    /// Drops every cached icon whose pid isn't in `pids`.
    public func retain(pids: some Sequence<Int32>) {
        let live = Set(pids)
        icons = icons.filter { live.contains($0.key) }
    }
}

/// A process in a "Top Processes" tile: its real app icon, name and a trailing value.
public struct ProcessRow: View {
    /// The height of one row, set by its 18 pt icon; used to reserve space for rows still loading.
    public static let rowHeight: CGFloat = 18

    private let pid: Int32
    private let name: String
    private let value: String

    /// Creates a row.
    ///
    /// - Parameters:
    ///   - pid: The process identifier, used to look up the app icon.
    ///   - name: The process name.
    ///   - value: The formatted value, for example "142%".
    public init(pid: Int32, name: String, value: String) {
        self.pid = pid
        self.name = name
        self.value = value
    }

    /// The row.
    public var body: some View {
        HStack(spacing: 6) {
            Image(nsImage: ProcessIconCache.shared.icon(for: pid))
                .resizable()
                .frame(width: Self.rowHeight, height: Self.rowHeight)
                .accessibilityHidden(true)
            Text(verbatim: name).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 8)
            Text(verbatim: value).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
