import KeyboardModel
import KeyboardViews
import SwiftUI

/// What the keys stand in.
struct HousingPart: View {
    @Binding var style: Style
    @State private var colorsPlate = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Tiles {
            Tile(title: String(localized: "None"), isChosen: style.housing == nil) { style.setCase(nil, inDark: scheme == .dark) } picture: {
                Image(systemName: "circle.slash").font(.title).foregroundStyle(.secondary)
            }
            ForEach(Housing.Finish.allCases, id: \.self) { finish in
                Tile(title: finish.title, isChosen: style.housing?.finish == finish) { style.setCase(finish, inDark: scheme == .dark) } picture: {
                    if let picture = LookPicture.housing(Housing(color, finish), size: CGSize(width: 80, height: 50)) { Image(uiImage: picture) }
                }
            }
        }
        VStack(spacing: 10) {
            if style.housing?.finish.takesHoles ?? true { Toggle("Small holes", isOn: $style[holesInDark: scheme == .dark]) }
            if style.housing?.showsHoles == true { Toggle("Light through the holes", isOn: $style.lightsHoles) }
            Toggle("Volume knob", isOn: $style.hasKnob)
            if style.housing != nil {
                Toggle("Colored line at the bottom", isOn: $style.hasStrip)
                Toggle("Brass screws", isOn: $style.hasScrews)
                Toggle("Smile on the space bar", isOn: $style.smiles)
            }
        }
        VStack(alignment: .leading, spacing: 14) {
            if style.housing != nil {
                Picker("Color of", selection: $colorsPlate) {
                    Text("Case").tag(false)
                    Text("Between the keys").tag(true)
                }
                .pickerStyle(.segmented)
            } else {
                Text("Between the keys").font(.headline)
            }
            Swatches(tint: colorsPlate || style.housing == nil ? $style[plateInDark: scheme == .dark] : $style[caseInDark: scheme == .dark])
        }
    }

    private var color: Tint { style[caseInDark: scheme == .dark] }
}

/// For the controls: what isn't there has a value to begin with.
extension Style {
    fileprivate var hasStrip: Bool {
        get { housing?.strip.isEmpty == false }
        set { housing?.strip = newValue ? Array(light.palette.stops(custom: light.color)) : [] }
    }

    fileprivate var lightsHoles: Bool {
        get { housing?.lightsHoles ?? true }
        set { housing?.lightsHoles = newValue }
    }

    fileprivate var hasScrews: Bool {
        get { housing?.hasScrews ?? false }
        set { housing?.hasScrews = newValue }
    }

    fileprivate var smiles: Bool {
        get { housing?.smiles ?? false }
        set { housing?.smiles = newValue }
    }
}
