import AppKit
import CoreAudio
import GaugeCore
import SystemKit

/// Who an audio process belongs to, as the mixer lists it.
struct AppIdentity: Equatable, Sendable {
    /// The app's bundle id: the key settings are saved under.
    let id: String
    /// The name to show, for example "Spotify".
    let name: String
    /// Where the app is, for its icon.
    let bundleURL: URL?
}

/// One app's audio being routed through Gauge.
@MainActor
protocol AppAudioRoute: AnyObject {
    /// The processes routed.
    var processObjectIDs: [AudioObjectID] { get }
    /// The output played through.
    var outputUID: String { get }
    /// Sets the gain, 0...2.
    func setVolume(_ volume: Float)
    /// Stops routing; the app plays as before.
    func stop()
}

/// The audio processes and the routing of their audio. ``SystemAppAudio`` is the real one.
@MainActor
protocol AppAudioSystem: AnyObject {
    /// Whether per-app audio works here (macOS 14.2 and later).
    var isSupported: Bool { get }
    /// The processes using audio, playing or not, other than Gauge's own.
    func processes() -> [AudioProcess]
    /// The app `process` belongs to, or nil for one that isn't an app's.
    func identity(of process: AudioProcess) -> AppIdentity?
    /// Starts routing `processObjectIDs` to `outputUID` at `volume`.
    func route(processObjectIDs: [AudioObjectID], outputUID: String, volume: Float) throws -> any AppAudioRoute
    /// Calls `handler` when the process list changes, until ``stopListening()``.
    func listen(_ handler: @escaping @MainActor () -> Void)
    /// Stops ``listen(_:)``.
    func stopListening()
}

/// Core Audio's process list and process taps.
@MainActor
final class SystemAppAudio: AppAudioSystem {
    private var token: AudioListenerToken?
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    var isSupported: Bool {
        if #available(macOS 14.2, *) { true } else { false }
    }

    func processes() -> [AudioProcess] {
        guard #available(macOS 14.2, *) else { return [] }
        return AudioProcesses.all().filter { $0.pid != ownPID }
    }

    func identity(of process: AudioProcess) -> AppIdentity? {
        guard let running = NSRunningApplication(processIdentifier: process.pid) else { return nil }
        if running.activationPolicy == .regular, let id = running.bundleIdentifier {
            return AppIdentity(id: id, name: running.localizedName ?? id, bundleURL: running.bundleURL)
        }
        // A helper (a browser's renderer, an app's audio service): the app it sits inside, or
        // the running app whose bundle id its own starts with.
        if let app = Self.enclosingApp(running.bundleURL), let id = app.bundleIdentifier {
            let name = FileManager.default.displayName(atPath: app.bundlePath).replacingOccurrences(
                of: ".app", with: "")
            return AppIdentity(id: id, name: name, bundleURL: app.bundleURL)
        }
        let helperID = running.bundleIdentifier ?? process.bundleID
        let owner = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in app.bundleIdentifier.map { (app, $0) } }
            .filter { helperID.hasPrefix($0.1 + ".") }
            .max { $0.1.count < $1.1.count }
        if let (app, id) = owner {
            return AppIdentity(id: id, name: app.localizedName ?? id, bundleURL: app.bundleURL)
        }
        guard !helperID.isEmpty else { return nil }
        return AppIdentity(id: helperID, name: running.localizedName ?? helperID, bundleURL: running.bundleURL)
    }

    /// The outermost `.app` bundle containing `url` other than itself, if any.
    private static func enclosingApp(_ url: URL?) -> Bundle? {
        guard let url else { return nil }
        var components = url.pathComponents
        components.removeLast()
        guard let index = components.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        let path = NSString.path(withComponents: Array(components[...index]))
        return Bundle(path: path)
    }

    func route(processObjectIDs: [AudioObjectID], outputUID: String, volume: Float) throws -> any AppAudioRoute {
        guard #available(macOS 14.2, *) else { throw SystemKitError.commandFailed("process taps need macOS 14.2") }
        return TapRoute(
            router: try ProcessTapRouter(processObjectIDs: processObjectIDs, outputUID: outputUID, volume: volume))
    }

    func listen(_ handler: @escaping @MainActor () -> Void) {
        guard #available(macOS 14.2, *) else { return }
        token = AudioProcesses.listen { MainActor.assumeIsolated { handler() } }
    }

    func stopListening() {
        token?.cancel()
        token = nil
    }
}

/// A ``ProcessTapRouter`` as an ``AppAudioRoute``.
@available(macOS 14.2, *)
@MainActor
private final class TapRoute: AppAudioRoute {
    private let router: ProcessTapRouter

    init(router: ProcessTapRouter) {
        self.router = router
    }

    var processObjectIDs: [AudioObjectID] { router.processObjectIDs }
    var outputUID: String { router.outputUID }
    func setVolume(_ volume: Float) { router.setVolume(volume) }
    func stop() { router.stop() }
}

/// No per-app audio: for tests and previews of the rest of the module.
@MainActor
final class NoAppAudio: AppAudioSystem {
    var isSupported: Bool { false }
    func processes() -> [AudioProcess] { [] }
    func identity(of process: AudioProcess) -> AppIdentity? { nil }

    func route(processObjectIDs: [AudioObjectID], outputUID: String, volume: Float) throws -> any AppAudioRoute {
        throw SystemKitError.commandFailed("no per-app audio")
    }

    func listen(_ handler: @escaping @MainActor () -> Void) {}
    func stopListening() {}
}
