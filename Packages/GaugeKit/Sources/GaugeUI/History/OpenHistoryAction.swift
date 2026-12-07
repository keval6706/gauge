import GaugeCore
import SwiftUI

/// Opens the history window for a feature. The app puts one in the environment while
/// history is on and the store is open.
public struct OpenHistoryAction: Sendable {
    private let action: @MainActor @Sendable (FeatureID) -> Void

    /// Creates an action that runs `action` with the feature whose history to show.
    public init(_ action: @escaping @MainActor @Sendable (FeatureID) -> Void) {
        self.action = action
    }

    /// Opens `feature`'s history.
    @MainActor public func callAsFunction(_ feature: FeatureID) {
        action(feature)
    }
}

private struct OpenHistoryKey: EnvironmentKey {
    static let defaultValue: OpenHistoryAction? = nil
}

extension EnvironmentValues {
    /// Opens a feature's history window; `nil` (the default) when history can't be shown.
    public var openHistory: OpenHistoryAction? {
        get { self[OpenHistoryKey.self] }
        set { self[OpenHistoryKey.self] = newValue }
    }
}

extension View {
    /// Makes this dropdown graph open `feature`'s history when clicked (spec §5.9).
    ///
    /// Without an ``EnvironmentValues/openHistory`` action the view is unchanged.
    public func opensHistory(of feature: FeatureID) -> some View {
        modifier(OpensHistory(feature: feature))
    }
}

/// Wraps the content in a plain button with a hover glyph when history can be opened.
private struct OpensHistory: ViewModifier {
    let feature: FeatureID
    @Environment(\.openHistory) private var openHistory
    @State private var isHovering = false

    func body(content: Content) -> some View {
        if let openHistory {
            Button {
                openHistory(feature)
            } label: {
                content
                    .overlay(alignment: .topTrailing) {
                        if isHovering {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text("Show History", bundle: .module))
            .accessibilityHint(Text("Shows history", bundle: .module))
            .onHover { isHovering = $0 }
        } else {
            content
        }
    }
}
