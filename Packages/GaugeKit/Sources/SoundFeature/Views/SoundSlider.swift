import SwiftUI

/// The Sound dropdown's slider, in two sizes.
///
/// - ``Style/large``: a Control Center capsule with the symbol inside its filled end and a
///   knob at the value. Clicking the symbol runs `onSymbolTap` (mute); dragging or clicking
///   elsewhere sets the value.
/// - ``Style/compact``: a thin track with a knob, for app rows. With a `mark`, a tick shows
///   that value (100%) and the fill past it turns orange, for a boost.
struct SoundSlider: View {
    enum Style {
        case large
        case compact
    }

    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var style: Style = .large
    /// The symbol inside a large slider's filled end.
    var symbol: String?
    /// A value to mark (100%); the fill past it is orange, for a boost.
    var mark: Double?
    /// Draws the fill grey, for muted.
    var isDimmed = false
    /// What VoiceOver calls the slider.
    var label: Text
    /// Called when the symbol of a large slider is clicked.
    var onSymbolTap: (() -> Void)?
    /// Called when a drag starts (true) and ends (false).
    var onEditingChanged: (Bool) -> Void = { _ in }

    @Environment(\.isEnabled) private var isEnabled
    @State private var isDragging = false

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            switch style {
            case .large: large(width: geometry.size.width)
            case .compact: compact(width: geometry.size.width)
            }
        }
        .frame(height: style == .large ? Self.largeHeight : Self.compactKnob)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { gestureWidth = $0 }
        .contentShape(.rect)
        .gesture(drag)
        .modifier(SliderScrolling(value: $value, range: range) { onEditingChanged(false) })
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: value.formatted(.percent.precision(.fractionLength(0)))))
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 20
            switch direction {
            case .increment: value = min(value + step, range.upperBound)
            case .decrement: value = max(value - step, range.lowerBound)
            @unknown default: break
            }
        }
    }

    // MARK: - Large

    static let largeHeight: CGFloat = 26

    private func large(width: CGFloat) -> some View {
        let knob = Self.largeHeight
        let usable = max(width - knob, 0)
        let fill = knob + usable * CGFloat(fraction)
        let markX = markFraction.map { knob / 2 + usable * CGFloat($0) }
        let boosting = !isDimmed && markX.map { fill - knob / 2 > $0 } == true
        return ZStack(alignment: .leading) {
            Capsule().fill(.primary.opacity(0.13))
            HStack(spacing: 0) {
                Rectangle()
                    .fill(isDimmed ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.accentColor))
                    .frame(width: boosting ? markX ?? fill : fill)
                if boosting, let markX {
                    Rectangle().fill(Color.orange).frame(width: fill - markX)
                }
            }
            .frame(width: fill, alignment: .leading)
            .clipShape(Capsule())
            if let markX {
                Capsule()
                    .fill(.black.opacity(0.25))
                    .frame(width: 2, height: 16)
                    .offset(x: markX - 1)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: knob, height: knob)
                    .contentTransition(.symbolEffect(.replace))
            }
            Circle()
                .fill(.white)
                .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
                .frame(width: knob - 2, height: knob - 2)
                .offset(x: fill - knob + 1)
        }
        .frame(height: knob)
    }

    /// Where ``mark`` sits along the slider, 0...1.
    private var markFraction: Double? {
        let span = range.upperBound - range.lowerBound
        guard let mark, span > 0 else { return nil }
        return min(max((mark - range.lowerBound) / span, 0), 1)
    }

    // MARK: - Compact

    static let compactKnob: CGFloat = 14
    private static let compactTrack: CGFloat = 4

    private func compact(width: CGFloat) -> some View {
        let knob = Self.compactKnob
        let usable = width - knob
        let knobX = usable * CGFloat(fraction)
        let markFraction = mark.map { min(max(($0 - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1) }
        let markX = markFraction.map { usable * CGFloat($0) }
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(.primary.opacity(0.12))
                .frame(height: Self.compactTrack)
                .padding(.horizontal, knob / 2)
            fillShape(width: knobX, markX: markX)
                .padding(.leading, knob / 2)
            if let markX {
                Capsule()
                    .fill(.primary.opacity(0.3))
                    .frame(width: 1.5, height: 8)
                    .offset(x: knob / 2 + markX - 0.75)
            }
            Circle()
                .fill(.white)
                .shadow(color: .black.opacity(isDragging ? 0.3 : 0.22), radius: isDragging ? 2.5 : 1.5, y: 0.5)
                .overlay(Circle().strokeBorder(.black.opacity(0.08), lineWidth: 0.5))
                .frame(width: knob, height: knob)
                .offset(x: knobX)
        }
        .frame(height: knob)
    }

    @ViewBuilder private func fillShape(width: CGFloat, markX: CGFloat?) -> some View {
        let base = isDimmed ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.accentColor)
        if let markX, width > markX, !isDimmed {
            HStack(spacing: 0) {
                Rectangle().fill(Color.accentColor).frame(width: markX)
                Rectangle().fill(Color.orange).frame(width: width - markX)
            }
            .frame(height: Self.compactTrack)
            .clipShape(Capsule())
        } else {
            Capsule().fill(base).frame(width: max(width, 0), height: Self.compactTrack)
        }
    }

    // MARK: - Dragging

    @State private var startedOnSymbol = false

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { gesture in
                guard isEnabled else { return }
                if !isDragging {
                    isDragging = true
                    startedOnSymbol =
                        style == .large && onSymbolTap != nil && gesture.startLocation.x < Self.largeHeight
                    onEditingChanged(true)
                }
                let moved = abs(gesture.translation.width) > 3
                if startedOnSymbol && !moved { return }
                startedOnSymbol = false
                setValue(at: gesture.location.x, width: gestureWidth)
            }
            .onEnded { gesture in
                if startedOnSymbol && abs(gesture.translation.width) <= 3 { onSymbolTap?() }
                isDragging = false
                startedOnSymbol = false
                onEditingChanged(false)
            }
    }

    /// The slider's width, measured as it lays out, for mapping a drag to a value.
    @State private var gestureWidth: CGFloat = 1

    private func setValue(at position: CGFloat, width: CGFloat) {
        let knob = style == .large ? Self.largeHeight : Self.compactKnob
        let usable = max(width - knob, 1)
        let share = min(max((position - knob / 2) / usable, 0), 1)
        value = range.lowerBound + (range.upperBound - range.lowerBound) * share
    }
}
