import AppKit
import Testing

@testable import SwitcherFeature

/// Prints what the lister finds on this Mac; runs only when GAUGE_SWITCHER_PROBE is set.
struct ListerProbe {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["GAUGE_SWITCHER_PROBE"] != nil))
    @MainActor func printsTheWindowsOnThisMac() {
        let apps = NSWorkspace.shared.runningApplications.map { app in
            ListedApp(
                app: SwitcherApp(
                    pid: app.processIdentifier, bundleID: app.bundleIdentifier, name: app.localizedName ?? "",
                    bundleURL: app.bundleURL, isHidden: app.isHidden),
                isRegular: app.activationPolicy == .regular, bundlePath: app.bundleURL?.path)
        }
        let snapshot = WindowLister.list(
            apps: apps, ownPID: getpid(), ownWindows: [:], screens: NSScreen.screens.map(\.frame))
        print("AX trusted:", AXIsProcessTrusted())
        for entry in snapshot.entries.sorted(by: { $0.appName < $1.appName }) {
            print(
                "PROBE", entry.appName, "|", entry.displayTitle, "| min", entry.isMinimized, "full", entry.isFullscreen,
                "otherSpace", entry.isOnOtherSpace, "app", entry.isApp)
        }
    }
}
