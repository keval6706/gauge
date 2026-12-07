import Foundation
import Testing

@testable import Gauge

/// Pins the Settings "Updates" section's behaviour against a fake updater.
@MainActor
struct UpdatesModelTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_796_000_000)

    private func pair(canCheck: Bool = false, configured: Bool = true) -> (UpdatesModel, FakeUpdater) {
        let fake = FakeUpdater()
        fake.canCheckForUpdates = canCheck
        let model = UpdatesModel(
            updater: fake, isConfigured: configured, appVersion: "1.0", now: { [fixedDate] in fixedDate })
        return (model, fake)
    }

    private func model() -> UpdatesModel { pair().0 }

    @Test func toggleStartsOffBeforeConsent() {
        #expect(model().automaticallyChecks == false)
    }

    @Test func toggleWritesThrough() {
        let (model, fake) = pair()
        model.automaticallyChecks = true
        #expect(fake.automaticallyChecksForUpdates)
    }

    @Test func checkNowCallsUpdaterOnce() {
        let (model, fake) = pair(canCheck: true)
        model.checkNow()
        #expect(fake.checkCount == 1)
    }

    @Test func checkNowDisabledWhileChecking() {
        let (model, fake) = pair(canCheck: false)
        #expect(!model.canCheckNow)
        model.checkNow()
        #expect(fake.checkCount == 0)
    }

    @Test func unconfiguredDisablesEverything() {
        let (model, fake) = pair(canCheck: true, configured: false)
        #expect(!model.canCheckNow)
        model.checkNow()
        #expect(fake.checkCount == 0)
        #expect(model.statusLine == "Updates aren't set up in this build.")
    }

    @Test func unconfiguredToggleDoesNotWriteConsent() {
        let (model, fake) = pair(configured: false)
        model.automaticallyChecks = true
        #expect(!fake.automaticallyChecksForUpdates)
    }

    @Test func stateChangeRefreshesStatusLine() {
        let (model, fake) = pair()
        #expect(model.statusLine.contains("never checked"))
        fake.lastUpdateCheckDate = fixedDate
        fake.onStateChange?()
        #expect(model.statusLine.contains("last checked"))
    }

    @Test func stateChangeRefreshesCanCheckNow() {
        let (model, fake) = pair(canCheck: true)
        fake.canCheckForUpdates = false
        fake.onStateChange?()
        #expect(!model.canCheckNow)
    }
}
