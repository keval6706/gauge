import AppKit
import SwiftUI

/// The app's name, version and licence, a link to its source, Check for Updates and Quit.
struct AboutPane: View {
    @Environment(UpdatesModel.self) private var updates
    /// Where the source code lives. Placeholder until the repository is public.
    static let sourceURL = URL(string: "https://github.com/kevalgangani/gauge")
    private static let iconSide: CGFloat = 88
    /// Space between the icon, name and version lines.
    private static let lineSpacing: CGFloat = 4
    /// Extra space above the licence line, setting it apart from the version.
    private static let licenseTopPadding: CGFloat = 8
    /// Space above and below the icon block inside its group.
    private static let blockVerticalPadding: CGFloat = 12

    /// The side, in pixels, the icon is rendered at: the shown size at 2x, with room to spare.
    private static let iconRenderSide: CGFloat = 256

    /// The app's icon as Finder shows it, from the bundle on disk; the running app's icon
    /// when the bundle can't be found. (The bundle has both `AppIcon.icon` for macOS 26 and
    /// the asset-catalog icon for macOS 14–15; Icon Services picks the right one.)
    ///
    /// Icon Services hands back an image that draws lazily, and SwiftUI draws its generic
    /// placeholder instead, so the icon is rendered to a bitmap first.
    static func appIcon(bundlePath: String = Bundle.main.bundlePath) -> NSImage {
        guard FileManager.default.fileExists(atPath: bundlePath) else { return NSApp.applicationIconImage }
        let icon = NSWorkspace.shared.icon(forFile: bundlePath)
        let size = NSSize(width: iconRenderSide, height: iconRenderSide)
        var rect = NSRect(origin: .zero, size: size)
        guard let bitmap = icon.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return icon }
        return NSImage(cgImage: bitmap, size: size)
    }

    var body: some View {
        Form {
            Section {
                SettingsPageHeader(appearance: .about)
            }
            Section {
                VStack(spacing: Self.lineSpacing) {
                    Image(nsImage: Self.appIcon())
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
            Section {
                if let sourceURL = Self.sourceURL {
                    Link("Source code on GitHub", destination: sourceURL)
                }
                Button("Check for Updates…") {
                    updates.checkNow()
                }
                .disabled(!updates.canCheckNow)
                LabeledContent {
                    Button("Quit Gauge") {
                        NSApp.terminate(nil)
                    }
                    .centeredInFormRow()
                } label: {
                    Text("Quitting removes Gauge from the menu bar.")
                }
            }
        }
        .formStyle(.grouped)
    }

    /// The marketing version, or "—" when the bundle has none.
    static var version: String { infoString("CFBundleShortVersionString") }
    private static var build: String { infoString("CFBundleVersion") }

    private static func infoString(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—"
    }
}
