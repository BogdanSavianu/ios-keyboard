import KeyboardModel
import SwiftUI

/// What the light does. The keys above can be pressed to see it.
struct LightPart: View {
    @Binding var light: LightSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("When you press").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                ForEach(PressEffect.allCases, id: \.self) { effect in
                    Chip(title: effect.title, isChosen: light.press == effect) { light.press = effect }
                }
            }
        }
        LabeledContent("Background") {
            Picker("Background", selection: $light.background) {
                ForEach(BackgroundEffect.allCases, id: \.self) { Text($0.title) }
            }
        }
        if !light.isOff || light.strength == 0 {
            VStack(alignment: .leading, spacing: 10) {
                Text("Colors").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 10) {
                    ForEach(Palette.allCases, id: \.self) { palette in
                        PaletteChip(palette: palette, custom: light.color, isChosen: light.palette == palette) { light.palette = palette }
                    }
                }
                if light.palette == .custom { ColorPicker("My color", selection: $light.color.color, supportsOpacity: false) }
            }
            VStack(spacing: 6) {
                LabeledSlider(title: "Strength", value: $light.strength)
                LabeledSlider(title: "Speed", value: $light.speed)
            }
        }
    }
}
