import KeyboardModel
import KeyboardViews
import SwiftUI

struct LightSection: View {
    @Binding var settings: Settings

    var body: some View {
        Section("Light") {
            Picker("When you press", selection: $settings.light.press) {
                ForEach(PressEffect.allCases, id: \.self) { Text($0.title) }
            }
            Picker("Background", selection: $settings.light.background) {
                ForEach(BackgroundEffect.allCases, id: \.self) { Text($0.title) }
            }
            if !settings.light.isOff || settings.light.strength == 0 {
                Picker("Colors", selection: $settings.light.palette) {
                    ForEach(Palette.allCases, id: \.self) { Text($0.title) }
                }
                if settings.light.palette == .custom {
                    ColorPicker("My color", selection: color, supportsOpacity: false)
                }
                LabeledSlider(title: "Strength", value: $settings.light.strength)
                LabeledSlider(title: "Speed", value: $settings.light.speed)
            }
        }
    }

    private var color: Binding<Color> {
        Binding {
            let color = settings.light.color
            return Color(red: color.red, green: color.green, blue: color.blue)
        } set: {
            settings.light.color = UIColor($0).tint
        }
    }
}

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
