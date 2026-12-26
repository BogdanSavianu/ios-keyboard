import KeyboardModel
import KeyboardViews
import SwiftUI

/// An amount, on a knob of metal with lights around it.
struct Knob: View {
    var title: LocalizedStringResource
    @Binding var value: Double
    var range = 0.0...1.0
    /// Where the page itself lets one feel it.
    var clicks = true

    var body: some View {
        let share = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        let text = (value / range.upperBound).formatted(.percent.precision(.fractionLength(0)))
        VStack(spacing: 2) {
            TurningKnob(level: share, label: String(localized: title), spoken: text) { value = range.lowerBound + $0 * (range.upperBound - range.lowerBound) }
                .frame(width: 92, height: 92)
            VStack(spacing: 0) {
                Text(title).font(.footnote.weight(.semibold))
                Text(text).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: clicks ? Int(share * 12) : 0)
    }
}

/// A knob that clicks from one thing to the next.
struct KnobChoice<Value: Hashable>: View {
    var title: LocalizedStringResource
    var values: [Value]
    @Binding var chosen: Value
    var name: (Value) -> String

    var body: some View {
        let last = Double(max(values.count - 1, 1))
        TurningKnob(level: Double(values.firstIndex(of: chosen) ?? 0) / last, stops: values.count, label: String(localized: title), spoken: name(chosen)) {
            let new = values[Int(($0 * last).rounded())]
            if new != chosen { chosen = new }
        }
        .frame(width: 104, height: 104)
    }
}

/// The one of the keyboard, larger.
private struct TurningKnob: UIViewRepresentable {
    var level: Double
    var stops: Int?
    var label: String
    var spoken: String
    var turned: (Double) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glow) private var glow
    @Environment(\.displayScale) private var scale

    func makeUIView(context: Context) -> Holder {
        let holder = Holder(knob: KnobView(stops: stops))
        holder.knob.holdsTheList()
        return holder
    }

    func updateUIView(_ view: Holder, context: Context) {
        let knob = view.knob
        knob.turned = { level, _ in turned(level) }
        knob.spoken = { spoken }
        knob.accessibilityLabel = label
        // Only its colors: with its strength and speed in it, a knob that turns those was drawn again at every step.
        var colors = LightSettings()
        (colors.palette, colors.color) = (glow.palette, glow.color)
        view.surface = (scheme.plastic.plate, colors, scale)
        if knob.isPale == context.environment.isEnabled { knob.isPale.toggle() }
        // A finger on it knows better.
        if !knob.isTurning, abs(knob.level - level) > 0.0005 { knob.turn(to: level) }
    }

    final class Holder: UIView {
        let knob: KnobView
        var surface: (plate: Tint, light: LightSettings, scale: Double)? { didSet { setNeedsLayout() } }

        init(knob: KnobView) {
            self.knob = knob
            super.init(frame: .zero)
            addSubview(knob)
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            knob.frame = bounds
            if let surface, bounds.width > 0 { knob.show(on: surface.plate, light: surface.light, scale: surface.scale) }
        }
    }
}
