import AppKit
import SwiftUI

/// The app's name, version and licence, a link to its source, Check for Updates and Quit.
struct AboutPane: View {
    @Environment(UpdatesModel.self) private var updates
    /// Where the source code lives. Placeholder until the repository is public.
    static let sourceURL = URL(string: "https://github.com/OWNER/gauge")
    private static let iconSide: CGFloat = 88
    /// Space between the icon, name and version lines.
    private static let lineSpacing: CGFloat = 4
    /// Extra space above the licence line, setting it apart from the version.
    private static let licenseTopPadding: CGFloat = 8
    /// Space above and below the icon block inside its group.
    private static let blockVerticalPadding: CGFloat = 12

    var body: some View {
        SettingsPage {
            SettingsGroup {
                VStack(spacing: Self.lineSpacing) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: Self.iconSide, height: Self.iconSide)
                        .accessibilityHidden(true)
                    Text("Gauge")
                        .font(.title2.bold())
                    Text("Version \(Self.version) (\(Self.build))")
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text("MIT License")
                        .foregroundStyle(.secondary)
                        .padding(.top, Self.licenseTopPadding)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Self.blockVerticalPadding)
            }
            SettingsGroup {
                if let sourceURL = Self.sourceURL {
                    Link("Source code on GitHub", destination: sourceURL)
                        // Keeps the link colour under the group's primary text colour.
                        .foregroundStyle(.tint)
                }
                Button("Check for Updates…") {
                    updates.checkNow()
                }
                .disabled(!updates.canCheckNow)
                LabeledContent {
                    Button("Quit Gauge") {
                        NSApp.terminate(nil)
                    }
                } label: {
                    Text("Quitting removes Gauge from the menu bar.")
                }
            }
        }
    }

    /// The marketing version, or "—" when the bundle has none.
    static var version: String { infoString("CFBundleShortVersionString") }
    private static var build: String { infoString("CFBundleVersion") }

    private static func infoString(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—"
    }
}
