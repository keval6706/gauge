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
}
