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

    /// The app `process` plays for: the app macOS holds responsible for it (a browser for its
    /// audio helper, Safari or Mail for a WebKit process), else the process itself if it is an
    /// app, else the app its executable lies in, else a running app whose bundle id its own
    /// starts with, else the process under its own name.
    func identity(of process: AudioProcess) -> AppIdentity? {
        if let owner = ProcessOwner.responsiblePID(for: process.pid), let identity = appIdentity(pid: owner) {
            return identity
        }
        let running = NSRunningApplication(processIdentifier: process.pid)
        if let running, running.activationPolicy == .regular, let id = running.bundleIdentifier {
            return AppIdentity(id: id, name: running.localizedName ?? id, bundleURL: running.bundleURL)
        }
        if let path = ProcessOwner.executablePath(process.pid), let app = ProcessOwner.outermostApp(containing: path),
            let identity = Self.identity(appAt: app)
        {
            return identity
        }
        let helperID = running?.bundleIdentifier ?? process.bundleID
        guard !helperID.isEmpty else { return nil }
        if let owner = Self.runningApp(owning: helperID) { return owner }
        return AppIdentity(id: helperID, name: running?.localizedName ?? helperID, bundleURL: running?.bundleURL)
    }

    /// The app running as `pid`, by its record or else the bundle around its executable.
    private func appIdentity(pid: pid_t) -> AppIdentity? {
        if let running = NSRunningApplication(processIdentifier: pid), let id = running.bundleIdentifier {
            return AppIdentity(id: id, name: running.localizedName ?? id, bundleURL: running.bundleURL)
        }
        guard let path = ProcessOwner.executablePath(pid), let app = ProcessOwner.outermostApp(containing: path) else {
            return nil
        }
        return Self.identity(appAt: app)
    }

    /// The app bundle at `path`, named as the Finder shows it.
    private static func identity(appAt path: String) -> AppIdentity? {
        guard let bundle = Bundle(path: path), let id = bundle.bundleIdentifier else { return nil }
        let name = (FileManager.default.displayName(atPath: path) as NSString).deletingPathExtension
        return AppIdentity(id: id, name: name, bundleURL: bundle.bundleURL)
    }

    /// The running app whose bundle id `helperID` extends (`com.google.Chrome.helper` for
    /// `com.google.Chrome`), the longest match.
    private static func runningApp(owning helperID: String) -> AppIdentity? {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in app.bundleIdentifier.map { (app, $0) } }
            .filter { helperID.hasPrefix($0.1 + ".") }
            .max { $0.1.count < $1.1.count }
            .map { app, id in AppIdentity(id: id, name: app.localizedName ?? id, bundleURL: app.bundleURL) }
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
