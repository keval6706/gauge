import AppKit
import CoreGraphics
import Observation
import os

/// Pictures of windows for the switcher's cards. One capture runs at a time, a slow one pauses
/// capturing for a while, and nothing is captured without Screen Recording permission or
/// while an app on the pause list is in front.
@MainActor
@Observable
final class PreviewStore {
    /// The most pictures kept.
    static let capacity = 48
    /// The longest side of a picture, in pixels, at the Normal preview size.
    static let basePixels: CGFloat = 640
    /// A capture slower than this pauses capturing.
    static let slowCapture: TimeInterval = 2
    /// The first pause, doubling with each slow capture in a row up to the longest.
    static let firstPause: TimeInterval = 30
    static let longestPause: TimeInterval = 600
    /// How often new pictures are shown while they come in.
    static let batchInterval: TimeInterval = 0.04

    private(set) var images: [CGWindowID: CGImage] = [:]
    @ObservationIgnored private var used: [CGWindowID] = []
    @ObservationIgnored private var incoming: [CGWindowID: CGImage] = [:]
    @ObservationIgnored private var flushScheduled = false
    @ObservationIgnored private var pausedUntil = Date.distantPast
    @ObservationIgnored private var nextPause = firstPause
    /// Bumped by each request and cancel; captures of an older request are skipped. Read from
    /// the capture queue, so it's behind a lock rather than on the main actor.
    @ObservationIgnored private let generation = Generation()
    @ObservationIgnored private let queue = DispatchQueue(
        label: "io.github.gauge.switcher.previews", qos: .userInitiated)

    /// Whether Gauge may take pictures of other apps' windows.
    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    /// Captures pictures of `windows`, in order, at `scale` of the normal size. Pictures
    /// already kept show at once and are replaced as fresh ones arrive.
    func request(_ windows: [CGWindowID], scale: CGFloat, pausedApps: [String]) {
        let current = generation.next()
        guard Self.hasPermission, Date.now >= pausedUntil, !Self.isFrontAppPaused(pausedApps), Self.isScreenInView
        else { return }
        let maxPixels = Self.basePixels * scale
        for window in windows {
            queue.async { [weak self] in
                guard let self, self.generation.isCurrent(current) else { return }
                let started = Date.now
                let image = WindowServer.capture(window: window).flatMap { Self.scaled($0, maxPixels: maxPixels) }
                let duration = Date.now.timeIntervalSince(started)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.received(image, for: window, duration: duration) }
                }
            }
        }
    }

    /// Stops captures that haven't started yet.
    func cancel() { _ = generation.next() }

    /// Forgets pictures of windows that no longer exist.
    func prune(keeping existing: Set<CGWindowID>) {
        images = images.filter { existing.contains($0.key) }
        used.removeAll { !existing.contains($0) }
    }

    func clear() {
        images = [:]
        used = []
    }

    private func received(_ image: CGImage?, for window: CGWindowID, duration: TimeInterval) {
        if duration > Self.slowCapture {
            pausedUntil = Date.now.addingTimeInterval(nextPause)
            nextPause = min(nextPause * 2, Self.longestPause)
            cancel()
        } else {
            nextPause = Self.firstPause
        }
        guard let image else { return }
        incoming[window] = image
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.batchInterval) { [weak self] in
            self?.flush()
        }
    }

    private func flush() {
        flushScheduled = false
        var updated = images
        for (window, image) in incoming {
            updated[window] = image
            used.removeAll { $0 == window }
            used.append(window)
        }
        incoming = [:]
        while used.count > Self.capacity { updated[used.removeFirst()] = nil }
        images = updated
    }

    /// `image` shrunk so its longest side is at most `maxPixels`.
    private nonisolated static func scaled(_ image: CGImage, maxPixels: CGFloat) -> CGImage? {
        let longest = CGFloat(max(image.width, image.height))
        guard longest > maxPixels else { return image }
        let factor = maxPixels / longest
        let width = Int(CGFloat(image.width) * factor)
        let height = Int(CGFloat(image.height) * factor)
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)
        else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }

    private static func isFrontAppPaused(_ pausedApps: [String]) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return false }
        return pausedApps.contains(front)
    }

    /// False while the screen is locked or another user is using it.
    private static var isScreenInView: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
        let onConsole = (session[kCGSessionOnConsoleKey as String] as? Bool) ?? true
        let locked = (session["CGSSessionScreenIsLocked"] as? Bool) ?? false
        return onConsole && !locked
    }
}

/// A counter shared between the main actor and the capture queue.
private final class Generation: Sendable {
    private let value = OSAllocatedUnfairLock(initialState: 0)

    /// Moves to a new generation and returns it.
    func next() -> Int {
        value.withLock { state in
            state += 1
            return state
        }
    }

    func isCurrent(_ generation: Int) -> Bool { value.withLock { $0 == generation } }
}
