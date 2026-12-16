import AppKit
import SwiftUI

/// A volume shown as a percent that turns into a field when clicked, for typing an exact value.
///
/// The field opens with the number selected, so typing replaces it. It takes "140" or "140%",
/// with the locale's decimal separator, clamped to `0...maximum` percent. Return or clicking
/// away sets it; Escape puts it back. Text that isn't a number beeps and stays for correction.
struct SoundPercentField: View {
    /// The volume, 1 being 100%.
    let value: Double
    /// The highest percent accepted.
    let maximum: Double
    /// The text shown while not editing (the percent, or "Muted").
    let display: Text
    /// Sets a typed volume, 1 being 100%.
    let onCommit: (Double) -> Void

    @State private var text = ""
    @State private var isEditing = false
    @FocusState private var isFocused: Bool

    var body: some View {
        if isEditing {
            TextField(text: $text) { EmptyView() }
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 72)
                .focused($isFocused)
                .onSubmit(commit)
                .onExitCommand { isEditing = false }
                .onChange(of: isFocused) { _, focused in if !focused, isEditing { commit() } }
                .onAppear { DispatchQueue.main.async { isFocused = true } }
        } else {
            Button {
                text = Self.number(value * 100)
                isEditing = true
            } label: {
                display
            }
            .buttonStyle(.plain)
            .help(Text("Click to type a volume", bundle: .module))
        }
    }

    private func commit() {
        guard let percent = Self.percent(from: text) else {
            NSSound.beep()
            return
        }
        isEditing = false
        let unchanged = Self.percent(from: Self.number(value * 100)) == percent
        onCommit(unchanged ? value : min(max(percent, 0), maximum) / 100)
    }

    /// The percent in `text`, or nil if it isn't a number: an optional "%" and the locale's
    /// decimal separator are accepted.
    nonisolated static func percent(from text: String, locale: Locale = .autoupdatingCurrent) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let number = trimmed.hasSuffix("%") ? String(trimmed.dropLast()) : trimmed
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        guard let value = formatter.number(from: number.trimmingCharacters(in: .whitespaces))?.doubleValue,
            value.isFinite
        else { return nil }
        return value
    }

    private static func number(_ percent: Double) -> String {
        percent.formatted(.number.precision(.fractionLength(0...1)))
    }
}
