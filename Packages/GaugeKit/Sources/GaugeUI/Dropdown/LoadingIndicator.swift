import SwiftUI

/// A small native spinner for content that hasn't arrived yet, labelled "Loading" for VoiceOver.
///
/// Use it in place of "—" while a model has no data but nothing has failed.
public struct LoadingIndicator: View {
    /// Creates a spinner.
    public init() {}

    /// The spinner.
    public var body: some View {
        ProgressView()
            .controlSize(.small)
            .accessibilityLabel(Text("Loading", bundle: .module))
    }
}
