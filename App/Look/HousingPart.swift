import KeyboardModel
import KeyboardViews
import SwiftUI

/// What the keys stand in.
struct HousingPart: View {
    @Binding var style: Style
    @State private var colorsPlate = false

    var body: some View {
        Tiles {
            Tile(title: String(localized: "None"), isChosen: style.housing == nil) { style.housing = nil } picture: {
                Image(systemName: "circle.slash").font(.title).foregroundStyle(.secondary)
            }
            ForEach(Housing.Finish.allCases, id: \.self) { finish in
                Tile(title: finish.title, isChosen: style.housing?.finish == finish) { choose(finish) } picture: {
                    if let picture = LookPicture.housing(Housing(color, finish), size: CGSize(width: 80, height: 50)) { Image(uiImage: picture) }
                }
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
            Swatches(tint: colorsPlate || style.housing == nil ? $style.plateColor : $style.housingColor)
        }
        if style.housing != nil {
            VStack(spacing: 10) {
                Toggle("Light along the edge", isOn: $style.hasStrip)
                Toggle("Brass screws", isOn: $style.hasScrews)
                Toggle("Smile on the space bar", isOn: $style.smiles)
            }
        }
    }

    private var color: Tint { style.housingColor }

    private func choose(_ finish: Housing.Finish) {
        // The plate stays as it was seen, whatever the new case is.
        if style.plate == nil { style.plate = Theme(style).plate }
        if style.housing == nil { style.housing = Housing(color, finish) } else { style.housing?.finish = finish }
    }
}

/// For the controls: what isn't there has a value to begin with.
extension Style {
    fileprivate var housingColor: Tint {
        get { housing?.color ?? original.housing?.color ?? (isDark ? Tint(0x55555C) : Tint(0xF6F6F4)) }
        set { housing?.color = newValue }
    }

    fileprivate var plateColor: Tint {
        get { Theme(self).plate }
        set { (plate, isNight) = (newValue, newValue.luminance < 0.18) }
    }

    fileprivate var hasStrip: Bool {
        get { housing?.strip.isEmpty == false }
        set { housing?.strip = newValue ? Array(light.palette.stops(custom: light.color)) : [] }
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
