import CoreAudio
import Foundation
import SystemKit
import Testing

@testable import SoundFeature

/// A route that only records what it was asked.
@MainActor
final class FakeRoute: AppAudioRoute {
    let processObjectIDs: [AudioObjectID]
    let outputUID: String
    private(set) var volume: Float
    private(set) var isStopped = false

    init(processObjectIDs: [AudioObjectID], outputUID: String, volume: Float) {
        self.processObjectIDs = processObjectIDs
        self.outputUID = outputUID
        self.volume = volume
    }

    func setVolume(_ volume: Float) { self.volume = volume }
    func stop() { isStopped = true }
}

/// Processes and routing held in memory.
@MainActor
final class FakeAppAudio: AppAudioSystem {
    var isSupported = true
    var running: [(process: AudioProcess, identity: AppIdentity)] = []
    var refusesRoutes = false
    private(set) var routes: [FakeRoute] = []

    var live: [FakeRoute] { routes.filter { !$0.isStopped } }

    func processes() -> [AudioProcess] { running.map(\.process) }

    func identity(of process: AudioProcess) -> AppIdentity? {
        running.first { $0.process == process }?.identity
    }

    func route(processObjectIDs: [AudioObjectID], outputUID: String, volume: Float) throws -> any AppAudioRoute {
        if refusesRoutes { throw SystemKitError.commandFailed("refused") }
        let route = FakeRoute(processObjectIDs: processObjectIDs, outputUID: outputUID, volume: volume)
        routes.append(route)
        return route
    }

    func listen(_ handler: @escaping @MainActor () -> Void) {}
    func stopListening() {}

    func add(
        _ objectID: AudioObjectID, app id: String, name: String, playing: Bool = true, devices: [AudioObjectID] = []
    ) {
        running.append(
            (
                AudioProcess(
                    objectID: objectID, pid: pid_t(objectID), bundleID: id, isPlaying: playing,
                    outputDeviceIDs: devices),
                AppIdentity(id: id, name: name, bundleURL: nil)
            ))
    }
}

@MainActor
struct AppAudioModelTests {
    private func defaults(_ name: String = #function) throws -> UserDefaults {
        let defaults = try #require(UserDefaults(suiteName: "apps-\(name)"))
        defaults.removePersistentDomain(forName: "apps-\(name)")
        return defaults
    }

    private func model(_ system: FakeAppAudio, _ defaults: UserDefaults, defaultUID: String? = "speakers")
        -> AppAudioModel
    {
        AppAudioModel(system: system, defaults: defaults) {
            AppAudioOutputs(
                connected: ["speakers", "airpods"], defaultUID: defaultUID, defaultID: 100,
                transports: [100: .builtIn, 101: .bluetooth, 102: .virtual])
        }
    }

    private func system() -> FakeAppAudio {
        let system = FakeAppAudio()
        system.add(1, app: "com.spotify.client", name: "Spotify")
        system.add(2, app: "com.apple.Safari", name: "Safari")
        system.add(3, app: "com.apple.Notes", name: "Notes", playing: false)
        return system
    }

    @Test func listsAppsPlayingAudioByName() throws {
        let model = model(system(), try defaults())
        model.refresh()
        #expect(model.apps.map(\.name) == ["Safari", "Spotify"])
    }

    @Test func untouchedAppsAreNotRouted() throws {
        let system = system()
        model(system, try defaults()).refresh()
        #expect(system.routes.isEmpty)
    }

    @Test func changingAVolumeRoutesThatAppOnly() throws {
        let system = system()
        let model = model(system, try defaults())
        model.refresh()
        model.setVolume(1.4, app: "com.spotify.client")
        #expect(system.live.count == 1)
        #expect(system.live.first?.processObjectIDs == [1])
        #expect(system.live.first?.outputUID == "speakers")
        #expect(system.live.first?.volume == 1.4)
    }

    @Test func movingTheSliderAdjustsTheSameRoute() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        model.setVolume(0.3, app: "com.spotify.client")
        #expect(system.routes.count == 1)
        #expect(system.live.first?.volume == 0.3)
    }

    @Test func muteIsAZeroGain() throws {
        let system = system()
        let model = model(system, try defaults())
        model.toggleMute(app: "com.apple.Safari")
        #expect(system.live.first?.volume == 0)
    }

    @Test func backToStandardStopsTheRoute() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        model.reset(app: "com.spotify.client")
        #expect(system.live.isEmpty)
    }

    @Test func choosingAnOutputRoutesThere() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setOutput("airpods", app: "com.spotify.client")
        #expect(system.live.first?.outputUID == "airpods")
        #expect(system.live.first?.volume == 1)
    }

    @Test func aMissingChosenOutputFallsBackToTheDefault() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setOutput("gone", app: "com.spotify.client")
        #expect(system.live.first?.outputUID == "speakers")
    }

    @Test func anAppQuittingStopsItsRoute() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        system.running.removeAll { $0.identity.id == "com.spotify.client" }
        model.refresh()
        #expect(system.live.isEmpty)
    }

    @Test func aNewProcessOfTheAppIsRoutedToo() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.apple.Safari")
        system.add(9, app: "com.apple.Safari", name: "Safari")
        model.refresh()
        #expect(system.live.map(\.processObjectIDs) == [[2, 9]])
    }

    @Test func aRefusedRouteIsReportedAndNotRetriedUntilChanged() throws {
        let system = system()
        system.refusesRoutes = true
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        #expect(model.failedApps == ["Spotify"])
        system.refusesRoutes = false
        model.refresh()
        #expect(system.live.isEmpty)
        model.setVolume(0.6, app: "com.spotify.client")
        #expect(system.live.count == 1)
        #expect(model.failedApps.isEmpty)
    }

    @Test func pinnedAppsComeFirstAndStayListed() throws {
        let system = system()
        let model = model(system, try defaults())
        model.togglePin(app: "com.apple.Notes")
        #expect(model.apps.map(\.name) == ["Notes", "Safari", "Spotify"])
        #expect(model.apps.first?.isPinned == true)
    }

    @Test func settingsAreRestoredAtLaunch() throws {
        let system = system()
        let defaults = try defaults()
        model(system, defaults).setVolume(0.5, app: "com.spotify.client")
        let relaunched = FakeAppAudio()
        relaunched.running = system.running
        let model = model(relaunched, defaults)
        model.startIfNeeded()
        #expect(relaunched.live.first?.volume == 0.5)
    }

    @Test func nothingHappensWithoutSupport() throws {
        let system = system()
        system.isSupported = false
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        #expect(model.apps.isEmpty)
        #expect(system.routes.isEmpty)
    }

    /// An app playing through a device of its own (a call's voice processing device, which the
    /// device list doesn't show) is listed as managing its own audio, and never routed.
    @Test func anAppOnItsOwnDeviceIsLeftAlone() throws {
        let system = system()
        system.add(7, app: "us.zoom.xos", name: "zoom.us", devices: [999])
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "us.zoom.xos")
        #expect(model.apps.first { $0.id == "us.zoom.xos" }?.managesOwnAudio == true)
        #expect(system.live.isEmpty)
    }

    @Test func anAppOnTheDefaultOutputIsRoutedAsUsual() throws {
        let system = system()
        system.add(7, app: "com.example.Player", name: "Player", devices: [100])
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.example.Player")
        #expect(model.apps.first { $0.id == "com.example.Player" }?.managesOwnAudio == false)
        #expect(system.live.count == 1)
    }

    @Test func ownAudioIsPrivateOrVirtualDevicesOtherThanTheDefault() {
        let listed: [UInt32: AudioTransport] = [100: .builtIn, 102: .virtual, 103: .aggregate]
        #expect(AppAudioRules.managesOwnAudio(outputDeviceIDs: [999], listed: listed, defaultID: 100))
        #expect(AppAudioRules.managesOwnAudio(outputDeviceIDs: [102], listed: listed, defaultID: 100))
        #expect(AppAudioRules.managesOwnAudio(outputDeviceIDs: [103, 999], listed: listed, defaultID: 100))
        #expect(!AppAudioRules.managesOwnAudio(outputDeviceIDs: [100], listed: listed, defaultID: 100))
        #expect(!AppAudioRules.managesOwnAudio(outputDeviceIDs: [102], listed: listed, defaultID: 102))
        #expect(!AppAudioRules.managesOwnAudio(outputDeviceIDs: [100, 999], listed: listed, defaultID: 100))
        #expect(!AppAudioRules.managesOwnAudio(outputDeviceIDs: [], listed: listed, defaultID: 100))
    }

    @Test func rulesDecideRoutingGainAndBoost() {
        #expect(!AppAudioRules.needsRoute(.standard))
        #expect(AppAudioRules.needsRoute(AppAudioSetting(volume: 1.2)))
        #expect(AppAudioRules.gain(AppAudioSetting(volume: 3)) == 2)
        #expect(AppAudioRules.gain(AppAudioSetting(volume: 0.7, isMuted: true)) == 0)
        #expect(AppAudioRules.isBoosted(1.4))
        #expect(!AppAudioRules.isBoosted(1))
        let english = Locale(identifier: "en_US")
        #expect(AppAudioRules.percentText(1.4, locale: english) == "140%")
        #expect(AppAudioRules.percentText(0.65, locale: english) == "65%")
        #expect(AppAudioRules.percentText(9, locale: english) == "200%")
    }
}
