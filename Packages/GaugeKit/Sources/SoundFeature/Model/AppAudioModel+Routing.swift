import CoreAudio
import Foundation
import SystemKit

/// A route the mixer keeps, with what it was built for and how it was doing at the last check.
struct RouteRecord {
    let route: any AppAudioRoute
    /// The processes and output it was built for.
    let key: String
    /// Whether the app was playing at the last refresh.
    var isPlaying = false
    /// The frames it had played at the last check, nil before the first.
    var lastFrames: UInt64?
}

/// What the mixer remembers about routes that went wrong, so it retries once, then gives up and
/// lets the app play untouched rather than leave it silent.
struct RouteRecovery {
    /// Route keys already replaced once after getting stuck.
    var replaced: Set<String> = []
    /// Route keys that got stuck again after a replacement: left untouched.
    var abandoned: Set<String> = []
    /// Apps already retried once after a rebuild for a format change failed.
    var formatRetried: Set<String> = []
}

extension AppAudioModel {
    /// How often a routed app that is playing is checked for a stuck route.
    static let watchInterval: TimeInterval = 1.5
    /// How long to wait before retrying a route whose rebuild for a format change failed.
    static let formatRetryDelay: TimeInterval = 0.5

    /// Builds, updates and removes routes so each app plays as its setting says.
    ///
    /// An app is routed while its setting needs it. A route already playing stays while the app
    /// plays, even back at 100%, because handing the audio back to macOS mid-sound drops out;
    /// it is released when the app goes quiet or is reset.
    func updateRoutes(_ groups: [String: Group], devices: AppAudioOutputs, skipping untouchable: Set<String>) {
        for (id, record) in routes {
            guard let group = groups[id], !untouchable.contains(id), wantsRoute(id, group) else {
                routes.removeValue(forKey: id)
                record.route.stop()
                continue
            }
        }
        for (id, group) in groups where !untouchable.contains(id) && wantsRoute(id, group) && !failed.contains(id) {
            let setting = setting(id)
            guard
                let output = AppAudioRules.output(
                    for: setting, connected: devices.connected, defaultUID: devices.defaultUID)
            else { continue }
            let objects = group.processes.map(\.objectID).sorted()
            let key = "\(objects.map(String.init).joined(separator: ","))>\(output)"
            let gain = AppAudioRules.gain(setting)
            let isPlaying = group.processes.contains(where: \.isPlaying)
            if let record = routes[id], record.key == key {
                record.route.setGain(gain)
                routes[id]?.isPlaying = isPlaying
                continue
            }
            routes.removeValue(forKey: id)?.route.stop()
            guard !recovery.abandoned.contains(key) else { continue }
            let plan = RoutePlan(objects: objects, output: output, key: key, gain: gain, isPlaying: isPlaying)
            build(id, group: group, plan: plan)
        }
        failedApps = groups.filter { failed.contains($0.key) }.map(\.value.identity.name).sorted()
    }

    private func wantsRoute(_ id: String, _ group: Group) -> Bool {
        AppAudioRules.needsRoute(setting(id))
            || (routes[id] != nil && group.processes.contains(where: \.isPlaying))
    }

    /// What a route is to be built from.
    private struct RoutePlan {
        let objects: [AudioObjectID]
        let output: String
        let key: String
        let gain: Float
        let isPlaying: Bool
    }

    private func build(_ id: String, group: Group, plan: RoutePlan) {
        let appDevices = Array(Set(group.processes.flatMap(\.outputDeviceIDs))).sorted()
        do {
            let route = try system.route(
                processObjectIDs: plan.objects, appDevices: appDevices, outputUID: plan.output, gain: plan.gain,
                onConfigurationChange: { [weak self] in self?.configurationChanged(id) })
            routes[id] = RouteRecord(route: route, key: plan.key, isPlaying: plan.isPlaying)
        } catch {
            failed.insert(id)
            Self.logger.error("Couldn't route \(id, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    /// A route's format changed under it: it is rebuilt for the new one, and if that fails it
    /// gets one more try a moment later, when the device has settled.
    func configurationChanged(_ id: String) {
        routes.removeValue(forKey: id)?.route.stop()
        refresh()
        guard failed.contains(id), !recovery.formatRetried.contains(id) else { return }
        recovery.formatRetried.insert(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.formatRetryDelay) { [weak self] in
            MainActor.assumeIsolated {
                self?.failed.remove(id)
                self?.refresh()
            }
        }
    }

    // MARK: - Stuck routes

    /// Checks routes for being stuck while any app is routed.
    func updateWatching() {
        guard !routes.isEmpty else {
            stopWatching()
            return
        }
        guard watchTimer == nil else { return }
        let timer = Timer(timeInterval: Self.watchInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkRoutes() }
        }
        RunLoop.main.add(timer, forMode: .common)
        watchTimer = timer
    }

    func stopWatching() {
        watchTimer?.invalidate()
        watchTimer = nil
    }

    /// A route whose app played through a whole check without the route playing a frame is
    /// stuck (after sleep, a wedged device): it is removed at once, which unmutes the app, and
    /// built again. A second time for the same processes and output, the app is left untouched.
    func checkRoutes() {
        var stuck: [String] = []
        for (id, record) in routes {
            let frames = record.route.renderedFrames
            if record.isPlaying, let last = record.lastFrames, last == frames { stuck.append(id) }
            routes[id]?.lastFrames = record.isPlaying ? frames : nil
        }
        guard !stuck.isEmpty else { return }
        for id in stuck {
            guard let record = routes.removeValue(forKey: id) else { continue }
            record.route.stop()
            if recovery.replaced.insert(record.key).inserted == false {
                recovery.abandoned.insert(record.key)
                Self.logger.error("Left \(id, privacy: .public) untouched: its route keeps getting stuck")
            }
        }
        refresh()
    }
}
