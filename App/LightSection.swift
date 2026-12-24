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
                LabeledContent("Strength") {
                    Slider(value: $settings.light.strength, in: 0...1) { Text("Strength") }
                }
                LabeledContent("Speed") {
                    Slider(value: $settings.light.speed, in: 0...1) { Text("Speed") }
                }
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
