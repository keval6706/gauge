import Foundation
import Testing

@testable import SystemKit

/// Pins finding the app a helper process belongs to.
struct ProcessOwnerTests {
    @Test func aHelperDeepInsideAnAppBelongsToTheApp() {
        let helper =
            "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/1/"
            + "Helpers/Google Chrome Helper (Aperitif).app/Contents/MacOS/Google Chrome Helper (Aperitif)"
        #expect(ProcessOwner.outermostApp(containing: helper) == "/Applications/Google Chrome.app")
    }

    @Test func aProcessOutsideAnyAppHasNone() {
        let webKit = "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.GPU.xpc"
        #expect(ProcessOwner.outermostApp(containing: webKit + "/Contents/MacOS/com.apple.WebKit.GPU") == nil)
    }

    @Test func theTestRunnerIsResponsibleForItselfOrItsHost() {
        let me = ProcessInfo.processInfo.processIdentifier
        #expect(ProcessOwner.responsiblePID(for: me) != me)
        #expect(ProcessOwner.executablePath(me)?.isEmpty == false)
    }

    // A tree of processes: 1 launchd, 10 a Dock app, 20 its helper, 30 a helper's child,
    // 40 a daemon, 50 a menu bar app with no Dock icon.
    private static let parents: [pid_t: pid_t] = [10: 1, 20: 1, 30: 20, 40: 1, 50: 1]
    private static let regular: Set<pid_t> = [10]

    private static func owner(of pid: pid_t, responsible: pid_t?) -> pid_t? {
        ProcessOwner.regularAppOwner(
            of: pid, responsible: responsible, isRegularApp: { regular.contains($0) },
            parent: { parents[$0] ?? 0 })
    }

    @Test func aDockAppOwnsItself() {
        #expect(Self.owner(of: 10, responsible: nil) == 10)
    }

    @Test func aHelperBelongsToTheAppResponsibleForIt() {
        #expect(Self.owner(of: 20, responsible: 10) == 10)
    }

    @Test func aHelpersChildIsFoundThroughItsParents() {
        let parents: [pid_t: pid_t] = [30: 20, 20: 10, 10: 1]
        let found = ProcessOwner.regularAppOwner(
            of: 30, responsible: nil, isRegularApp: { $0 == 10 }, parent: { parents[$0] ?? 0 })
        #expect(found == 10)
    }

    @Test func daemonsAndMenuBarAppsHaveNoAppOwner() {
        #expect(Self.owner(of: 40, responsible: nil) == nil)
        #expect(Self.owner(of: 50, responsible: 40) == nil)
    }

    @Test func theParentSearchStops() {
        let found = ProcessOwner.regularAppOwner(
            of: 100, responsible: nil, isRegularApp: { $0 == 2 }, parent: { $0 - 1 })
        #expect(found == nil)
    }
}
