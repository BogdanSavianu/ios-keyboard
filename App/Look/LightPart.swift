import KeyboardModel
import SwiftUI

/// What the light does. The keys above can be pressed to see it.
struct LightPart: View {
    @Binding var light: LightSettings

    var body: some View {
        Panel(title: "When you press", columns: 4) { KeyChoices(values: PressEffect.allCases, chosen: $light.press) { $0.title } }
        Panel(title: "In the background", columns: 5) { KeyChoices(values: BackgroundEffect.allCases, chosen: $light.background) { $0.title } }
        let isOff = light.isOff && light.strength > 0
        VStack(spacing: 18) {
            Panel(title: "Colors", columns: 4) {
                ForEach(Palette.allCases, id: \.self) { palette in
                    PaletteKey(palette: palette, custom: light.color, isChosen: light.palette == palette) { light.palette = palette }
                }
                if light.palette == .custom {
                    Display { ColorPicker("My color", selection: $light.color.color, supportsOpacity: false).font(.subheadline).foregroundStyle(.white) }.wholeRow()
                }
            }
            Plate {
                Knob(title: "Strength", value: $light.strength)
                Knob(title: "Speed", value: $light.speed)
            }
        }
        // There is no light now that they could change.
        .disabled(isOff)
    }
}
