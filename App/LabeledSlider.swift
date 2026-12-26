import SwiftUI

/// VoiceOver takes the name from the row: a slider with a name of its own had it read twice.
struct LabeledSlider: View {
    var title: LocalizedStringKey
    @Binding var value: Double
    var range = 0.0...1.0

    var body: some View {
        LabeledContent(title) {
            Slider(value: $value, in: range)
                .accessibilityValue(Text(value / range.upperBound, format: .percent.precision(.fractionLength(0))))
        }
    }
}
