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
        let hasCase = style.housing != nil
        Plate {
            KeySwitch(title: "Small holes", symbol: "circle.grid.3x3.fill", isOn: $style[holesInDark: scheme == .dark], share: 0.1)
                .disabled(style.housing?.finish.takesHoles == false)
            KeySwitch(title: "Light through the holes", symbol: "rays", isOn: $style.lightsHoles, share: 0.25)
                .disabled(style.housing?.showsHoles != true)
            KeySwitch(title: "Volume knob", symbol: "dial.medium", isOn: $style.hasKnob, share: 0.4)
            KeySwitch(title: "Brass screws", symbol: "circle.and.line.horizontal", isOn: $style.hasScrews, share: 0.55).disabled(!hasCase)
            KeySwitch(title: "Line of color below", symbol: "paintbrush.pointed", isOn: $style.hasStrip, share: 0.7).disabled(!hasCase)
            KeySwitch(title: "Smile on the space bar", symbol: "face.smiling", isOn: $style.smiles, share: 0.85).disabled(!hasCase)
        }
        Panel(title: "Color of") {
            KeyChoices(values: hasCase ? [false, true] : [true], chosen: hasCase ? $colorsPlate : .constant(true)) {
                $0 ? String(localized: "Between the keys") : String(localized: "Case")
            }
            Swatches(tint: colorsPlate || !hasCase ? $style[plateInDark: scheme == .dark] : $style[caseInDark: scheme == .dark]).padding(8).wholeRow()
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
