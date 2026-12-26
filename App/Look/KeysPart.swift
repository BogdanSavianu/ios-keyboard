import KeyboardModel
import KeyboardViews
import SwiftUI

/// The shape of the keys, and how they are printed.
struct KeysPart: View {
    @Binding var style: Style
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Tiles {
            ForEach(KeyForm.allCases, id: \.self) { form in
                Tile(title: form.title, isChosen: style.form == form) { choose(form) } picture: { picture { $0.choose(form) } }
            }
        }
        if style.form == .flat {
            Panel(title: "Material", columns: 3) {
                KeyChoices(values: KeyboardModel.Settings.Material.allCases, chosen: $style.material) { $0.title }
            }
        }
        Panel(title: "Space") {
            Knob(title: "Around the keys", value: $style.spacing.margin, range: Spacing.margins)
            Knob(title: "Between keys", value: $style.spacing.gaps, range: Spacing.allGaps)
        }
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Letters")
            Tiles {
                ForEach(Lettering.allCases, id: \.self) { lettering in
                    Tile(title: lettering.title, isChosen: style.lettering == lettering) { style.lettering = lettering } picture: { picture { $0.lettering = lettering } }
                }
            }
        }
        Plate(columns: 1) { KeySwitch(title: "Always capitals", symbol: "capslock", isOn: $style.alwaysCapitals, share: 0.6, isLow: true) }
    }

    private func choose(_ form: KeyForm) { style.choose(form) }

    @ViewBuilder private func picture(_ change: (inout Style) -> Void) -> some View {
        let changed = { var changed = style; change(&changed); return changed }()
        if let picture = LookPicture.key(changed.alwaysCapitals ? "A" : "a", in: changed.seen(inDark: scheme == .dark), height: 54, scale: scale) { Image(uiImage: picture) }
    }
}

extension Style {
    /// Only flat keys can be seen through.
    fileprivate mutating func choose(_ form: KeyForm) {
        self.form = form
        if form != .flat, material == .clear { material = .solid }
    }
}
