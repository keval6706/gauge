import AppKit
import SwiftUI

/// The app's name, version and licence, a link to its source, and Quit.
struct AboutPane: View {
    /// Where the source code lives. Placeholder until the repository is public.
    static let sourceURL = URL(string: "https://github.com/OWNER/gauge")
    private static let iconSide: CGFloat = 88

    var body: some View {
        Form {
            Section {
                VStack(spacing: 4) {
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
                        .padding(.top, 8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            Section {
                if let sourceURL = Self.sourceURL {
                    Link("Source code on GitHub", destination: sourceURL)
                }
                LabeledContent {
                    Button("Quit Gauge") {
                        NSApp.terminate(nil)
                    }
                } label: {
                    Text("Quitting removes Gauge from the menu bar.")
                }
            }
        }
        .formStyle(.grouped)
    }

    private static var version: String { infoString("CFBundleShortVersionString") }
    private static var build: String { infoString("CFBundleVersion") }

    private static func infoString(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—"
    }
}
