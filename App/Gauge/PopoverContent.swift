import SwiftUI

/// A feature's detail view with the app's standard footer: Settings and Quit.
struct PopoverContent: View {
    let detail: AnyView
    /// Closes the popover before another window takes focus.
    let dismiss: () -> Void

    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            detail
            Divider()
            HStack {
                Button("Settings…", systemImage: "gearshape") {
                    dismiss()
                    // An LSUIElement app is never frontmost on its own; bring the
                    // Settings window forward instead of opening it behind other apps.
                    NSApp.activate()
                    openSettings()
                }
                Spacer()
                Button("Quit Gauge") {
                    NSApp.terminate(nil)
                }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }
}
