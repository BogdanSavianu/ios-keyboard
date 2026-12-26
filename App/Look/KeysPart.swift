import KeyboardModel
import KeyboardViews
import SwiftUI

/// The shape of the keys, and how they are printed.
struct KeysPart: View {
    @Binding var style: Style
    @Environment(\.displayScale) private var scale

    var body: some View {
        Tiles {
            ForEach(KeyForm.allCases, id: \.self) { form in
                Tile(title: form.title, isChosen: style.form == form) { choose(form) } picture: { picture { $0.choose(form) } }
            }
        }
        if style.form == .flat {
            VStack(alignment: .leading, spacing: 10) {
                Text("Material").font(.headline)
                Picker("Material", selection: $style.material) {
                    ForEach(KeyboardModel.Settings.Material.allCases, id: \.self) { Text($0.title) }
                }
                .pickerStyle(.segmented)
            }
        }
        VStack(alignment: .leading, spacing: 10) {
            Text("Space").font(.headline)
            LabeledSlider(title: "Margin", value: $style.spacing.margin, range: Spacing.margins)
            LabeledSlider(title: "Gaps", value: $style.spacing.gaps, range: Spacing.allGaps)
        }
        VStack(alignment: .leading, spacing: 10) {
            Text("Letters").font(.headline)
            Tiles {
                ForEach(Lettering.allCases, id: \.self) { lettering in
                    Tile(title: lettering.title, isChosen: style.lettering == lettering) { style.lettering = lettering } picture: { picture { $0.lettering = lettering } }
                }
            }
            Toggle("Always capitals", isOn: $style.alwaysCapitals)
        }
    }

    private func choose(_ form: KeyForm) { style.choose(form) }

    @ViewBuilder private func picture(_ change: (inout Style) -> Void) -> some View {
        let changed = { var changed = style; change(&changed); return changed }()
        if let picture = LookPicture.key(changed.alwaysCapitals ? "A" : "a", in: changed, height: 54, scale: scale) { Image(uiImage: picture) }
    }
}

extension Style {
    /// Only flat keys can be seen through.
    fileprivate mutating func choose(_ form: KeyForm) {
        self.form = form
        if form != .flat, material == .clear { material = .solid }
    }
}
