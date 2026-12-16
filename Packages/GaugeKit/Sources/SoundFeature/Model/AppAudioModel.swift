import CoreAudio
import Foundation
import GaugeCore
import Observation
import SystemKit

/// The mixer: the apps using audio, each one's volume, mute and output, and keeping their
/// audio routed to match. Only apps the user changed are routed; the rest play untouched.
@MainActor
@Observable
final class AppAudioModel {
    /// One app as the mixer lists it.
    struct App: Identifiable, Equatable {
        let id: String
        let name: String
        let bundleURL: URL?
        /// Whether it is playing now.
        let isPlaying: Bool
        /// Whether it is running (it has audio processes).
        let isRunning: Bool
        let setting: AppAudioSetting
        let isPinned: Bool
        /// Whether the app plays through a device of its own (a call's echo cancellation, a
        /// virtual device), so Gauge leaves it alone.
        var managesOwnAudio = false
    }

    private static let logger = Log.logger(category: "sound")
    private static let settingsKey = "sound.apps.settings"
    private static let pinnedKey = "sound.apps.pinned"
    /// How often the list is read while the dropdown is open or an app is routed, for apps
    /// starting and stopping playback, which Core Audio reports only per process.
    static let refreshInterval: TimeInterval = 2

    /// The apps to show: those playing, pinned, or changed and running, pinned first.
    private(set) var apps: [App] = []
    /// Apps whose audio couldn't be routed, by name; shown with a hint about the permission.
    private(set) var failedApps: [String] = []

    /// Whether per-app audio works on this Mac.
    var isSupported: Bool { system.isSupported }

    @ObservationIgnored private let system: any AppAudioSystem
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let outputs: @MainActor () -> AppAudioOutputs
    @ObservationIgnored private var settings: [String: AppAudioSetting]
    @ObservationIgnored private var pinned: [String]
    @ObservationIgnored private var routes: [String: any AppAudioRoute] = [:]
    @ObservationIgnored private var failed: Set<String> = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var isListening = false
    @ObservationIgnored private var isDetailOpen = false

    init(
        system: any AppAudioSystem, defaults: UserDefaults = .standard,
        outputs: @escaping @MainActor () -> AppAudioOutputs
    ) {
        self.system = system
        self.defaults = defaults
        self.outputs = outputs
        let data = defaults.data(forKey: Self.settingsKey)
        settings = data.flatMap { try? JSONDecoder().decode([String: AppAudioSetting].self, from: $0) } ?? [:]
        pinned = defaults.stringArray(forKey: Self.pinnedKey) ?? []
    }

    /// Starts applying saved settings when any app has one, so app volumes hold from launch
    /// whether or not a Sound item is shown.
    func startIfNeeded() {
        if settings.values.contains(where: AppAudioRules.needsRoute) { refresh() }
    }

    /// The dropdown opened or closed: the list is kept current while it shows.
    func setDetailOpen(_ open: Bool) {
        isDetailOpen = open
        refresh()
    }

    /// Reads the processes again, updates the list and the routes.
    func refresh() {
        guard system.isSupported else { return }
        let devices = outputs()
        var groups: [String: (identity: AppIdentity, processes: [AudioProcess])] = [:]
        for process in system.processes() {
            guard let identity = system.identity(of: process) else { continue }
            groups[identity.id, default: (identity, [])].processes.append(process)
        }
        let ownAudio = Set(
            groups.filter { Self.managesOwnAudio($0.value.processes, devices) }.map(\.key))
        updateRoutes(groups, devices: devices, skipping: ownAudio)
        let shown = groups.values.filter { group in
            group.processes.contains(where: \.isPlaying) || pinned.contains(group.identity.id)
                || AppAudioRules.needsRoute(setting(group.identity.id))
        }
        let listed = shown.map { group in
            App(
                id: group.identity.id, name: group.identity.name, bundleURL: group.identity.bundleURL,
                isPlaying: group.processes.contains(where: \.isPlaying), isRunning: true,
                setting: setting(group.identity.id), isPinned: pinned.contains(group.identity.id),
                managesOwnAudio: ownAudio.contains(group.identity.id))
        }
        apps = AppAudioRules.ordered(listed, id: \.id, name: \.name, pinned: pinned)
        updateTimer()
    }

    // MARK: - Changes

    /// Sets `app`'s volume, 0...2.
    func setVolume(_ volume: Double, app id: String) {
        change(id) { $0.volume = min(max(volume, 0), AppAudioRules.maximumVolume) }
    }

    /// Mutes or unmutes `app`.
    func toggleMute(app id: String) {
        change(id) { $0.isMuted.toggle() }
    }

    /// Plays `app` through the output `uid`, or the default output for nil.
    func setOutput(_ uid: String?, app id: String) {
        change(id) { $0.outputUID = uid }
    }

    /// Puts `app` back to 100%, unmuted, on the default output.
    func reset(app id: String) {
        change(id) { $0 = .standard }
    }

    /// Pins or unpins `app`; pinned apps stay listed, at the top.
    func togglePin(app id: String) {
        if let index = pinned.firstIndex(of: id) { pinned.remove(at: index) } else { pinned.append(id) }
        defaults.set(pinned, forKey: Self.pinnedKey)
        refresh()
    }

    /// Stops every route, for when Gauge quits; the apps play as before.
    func stopAll() {
        for route in routes.values { route.stop() }
        routes = [:]
        timer?.invalidate()
        timer = nil
        system.stopListening()
        isListening = false
    }

    private func setting(_ id: String) -> AppAudioSetting { settings[id] ?? .standard }

    private func change(_ id: String, _ update: (inout AppAudioSetting) -> Void) {
        var setting = setting(id)
        update(&setting)
        settings[id] = setting == .standard ? nil : setting
        failed.remove(id)
        if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: Self.settingsKey) }
        refresh()
    }

    // MARK: - Routing

    /// Whether every process of an app that is playing somewhere plays to its own device.
    private static func managesOwnAudio(_ processes: [AudioProcess], _ devices: AppAudioOutputs) -> Bool {
        let playing = processes.filter { !$0.outputDeviceIDs.isEmpty }
        return !playing.isEmpty
            && playing.allSatisfy {
                AppAudioRules.managesOwnAudio(
                    outputDeviceIDs: $0.outputDeviceIDs, listed: devices.transports, defaultID: devices.defaultID)
            }
    }

    private func updateRoutes(
        _ groups: [String: (identity: AppIdentity, processes: [AudioProcess])], devices: AppAudioOutputs,
        skipping ownAudio: Set<String>
    ) {
        let connected = devices.connected
        let defaultUID = devices.defaultUID
        for id in routes.keys
        where groups[id] == nil || !AppAudioRules.needsRoute(setting(id)) || ownAudio.contains(id) {
            routes.removeValue(forKey: id)?.stop()
        }
        for (id, group) in groups {
            let setting = setting(id)
            guard AppAudioRules.needsRoute(setting), !failed.contains(id), !ownAudio.contains(id),
                let output = AppAudioRules.output(for: setting, connected: connected, defaultUID: defaultUID)
            else { continue }
            let objects = group.processes.map(\.objectID).sorted()
            let gain = AppAudioRules.gain(setting)
            if let route = routes[id], route.processObjectIDs.sorted() == objects, route.outputUID == output {
                route.setVolume(gain)
                continue
            }
            routes.removeValue(forKey: id)?.stop()
            do {
                routes[id] = try system.route(processObjectIDs: objects, outputUID: output, volume: gain)
            } catch {
                failed.insert(id)
                Self.logger.error(
                    "Couldn't route \(id, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
        failedApps = groups.filter { failed.contains($0.key) }.map(\.value.identity.name).sorted()
    }

    /// Keeps the list current while the dropdown shows or any app is routed, and listens for
    /// processes coming and going.
    private func updateTimer() {
        let active = isDetailOpen || !routes.isEmpty
        if active, !isListening {
            isListening = true
            system.listen { [weak self] in self?.refresh() }
        }
        if active, timer == nil {
            let timer = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !active {
            timer?.invalidate()
            timer = nil
            if isListening {
                system.stopListening()
                isListening = false
            }
        }
    }
}

/// The outputs as the mixer needs them: which are connected, which is the default, and how
/// each listed device connects.
struct AppAudioOutputs: Equatable {
    /// The connected outputs' uids.
    var connected: Set<String> = []
    /// The default output's uid.
    var defaultUID: String?
    /// The default output's id.
    var defaultID: AudioObjectID?
    /// Every listed device's transport, by id.
    var transports: [AudioObjectID: AudioTransport] = [:]
}
