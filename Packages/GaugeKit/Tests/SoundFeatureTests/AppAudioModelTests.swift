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
    let appDevices: [AudioObjectID]
    let onConfigurationChange: @MainActor () -> Void
    private(set) var gain: Float
    private(set) var isStopped = false
    var renderedFrames: UInt64 = 0

    init(
        processObjectIDs: [AudioObjectID], appDevices: [AudioObjectID], outputUID: String, gain: Float,
        onConfigurationChange: @escaping @MainActor () -> Void
    ) {
        self.processObjectIDs = processObjectIDs
        self.appDevices = appDevices
        self.outputUID = outputUID
        self.gain = gain
        self.onConfigurationChange = onConfigurationChange
    }

    func setGain(_ gain: Float) { self.gain = gain }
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

    func route(
        processObjectIDs: [AudioObjectID], appDevices: [AudioObjectID], outputUID: String, gain: Float,
        onConfigurationChange: @escaping @MainActor () -> Void
    ) throws -> any AppAudioRoute {
        if refusesRoutes { throw SystemKitError.commandFailed("refused") }
        let route = FakeRoute(
            processObjectIDs: processObjectIDs, appDevices: appDevices, outputUID: outputUID, gain: gain,
            onConfigurationChange: onConfigurationChange)
        routes.append(route)
        return route
    }

    func listen(_ handler: @escaping @MainActor () -> Void) {}
    func stopListening() {}

    func add(
        _ objectID: AudioObjectID, app id: String, name: String, playing: Bool = true, devices: [AudioObjectID] = []
    ) {
        running.removeAll { $0.process.objectID == objectID }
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
        #expect(system.live.first?.gain == AudioVolumeCurve.gain(position: 1.4))
    }

    @Test func movingTheSliderAdjustsTheSameRoute() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        model.setVolume(0.3, app: "com.spotify.client")
        #expect(system.routes.count == 1)
        #expect(system.live.first?.gain == AudioVolumeCurve.gain(position: 0.3))
    }

    @Test func muteIsAZeroGain() throws {
        let system = system()
        let model = model(system, try defaults())
        model.toggleMute(app: "com.apple.Safari")
        #expect(system.live.first?.gain == 0)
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
        #expect(system.live.first?.gain == 1)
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
        #expect(relaunched.live.first?.gain == AudioVolumeCurve.gain(position: 0.5))
    }

    @Test func nothingHappensWithoutSupport() throws {
        let system = system()
        system.isSupported = false
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        #expect(model.apps.isEmpty)
        #expect(system.routes.isEmpty)
    }

    @Test func proAudioAndZoomAreLeftAlone() throws {
        let system = system()
        system.add(7, app: "us.zoom.xos", name: "zoom.us")
        system.add(8, app: "com.apple.logic10", name: "Logic Pro")
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "us.zoom.xos")
        model.setVolume(0.5, app: "com.apple.logic10")
        #expect(model.apps.filter(\.managesOwnAudio).map(\.name) == ["Logic Pro", "zoom.us"])
        #expect(system.live.isEmpty)
    }

    @Test func callAppsAreLeftAloneUntilAllowed() throws {
        let system = system()
        system.add(7, app: "com.hnc.Discord", name: "Discord")
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.hnc.Discord")
        #expect(model.apps.first { $0.id == "com.hnc.Discord" }?.isControllable == false)
        #expect(system.live.isEmpty)
        model.toggleCallAppControl(app: "com.hnc.Discord")
        #expect(system.live.count == 1)
        model.toggleCallAppControl(app: "com.hnc.Discord")
        #expect(system.live.isEmpty)
        #expect(model.apps.first { $0.id == "com.hnc.Discord" }?.setting.volume == 0.5)
    }

    @Test func aRouteBackAt100PercentStaysWhileTheAppPlays() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        model.setVolume(1, app: "com.spotify.client")
        #expect(system.live.count == 1)
        #expect(system.live.first?.gain == 1)
        system.add(1, app: "com.spotify.client", name: "Spotify", playing: false)
        model.refresh()
        #expect(system.live.isEmpty)
    }

    @Test func resetHandsTheAudioBackAtOnce() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        model.reset(app: "com.spotify.client")
        #expect(system.live.isEmpty)
    }

    @Test func aStuckRouteIsReplacedOnceThenLeftAlone() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        model.checkRoutes()
        model.checkRoutes()
        #expect(system.routes.count == 2)
        #expect(system.live.count == 1)
        model.checkRoutes()
        model.checkRoutes()
        #expect(system.routes.count == 2)
        #expect(system.live.isEmpty)
    }

    @Test func aRoutePlayingFramesIsNotStuck() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        model.checkRoutes()
        system.live.first?.renderedFrames = 512
        model.checkRoutes()
        #expect(system.routes.count == 1)
    }

    @Test func aFormatChangeRebuildsTheRoute() throws {
        let system = system()
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.spotify.client")
        system.live.first?.onConfigurationChange()
        #expect(system.routes.count == 2)
        #expect(system.live.count == 1)
    }

    @Test func theRouteIsToldWhereTheAppPlays() throws {
        let system = system()
        system.add(7, app: "com.example.Player", name: "Player", devices: [100])
        let model = model(system, try defaults())
        model.setVolume(0.5, app: "com.example.Player")
        #expect(system.live.first?.appDevices == [100])
    }

    @Test func appKindsComeFromTheBundleIDOrZoomsName() {
        #expect(AppAudioRules.kind(id: "us.zoom.xos", name: "zoom.us") == .ownAudio)
        #expect(AppAudioRules.kind(id: "com.example.helper", name: "Zoom Workplace") == .ownAudio)
        #expect(AppAudioRules.kind(id: "com.ableton.live", name: "Live") == .ownAudio)
        #expect(AppAudioRules.kind(id: "com.microsoft.teams2", name: "Microsoft Teams") == .callApp)
        #expect(AppAudioRules.kind(id: "com.hnc.Discord", name: "Discord") == .callApp)
        #expect(AppAudioRules.kind(id: "com.spotify.client", name: "Spotify") == .normal)
    }

    @Test func rulesDecideRoutingGainAndBoost() {
        #expect(!AppAudioRules.needsRoute(.standard))
        #expect(AppAudioRules.needsRoute(AppAudioSetting(volume: 1.2)))
        #expect(AppAudioRules.gain(AppAudioSetting(volume: 3)) == 4)
        #expect(AppAudioRules.gain(AppAudioSetting(volume: 0.5)) == 0.25)
        #expect(!AppAudioRules.needsRoute(AppAudioSetting(volume: 1.001)))
        #expect(AppAudioRules.gain(AppAudioSetting(volume: 0.7, isMuted: true)) == 0)
        #expect(AppAudioRules.isBoosted(1.4))
        #expect(!AppAudioRules.isBoosted(1))
        let english = Locale(identifier: "en_US")
        #expect(AppAudioRules.percentText(1.4, locale: english) == "140%")
        #expect(AppAudioRules.percentText(0.65, locale: english) == "65%")
        #expect(AppAudioRules.percentText(9, locale: english) == "200%")
    }
}
