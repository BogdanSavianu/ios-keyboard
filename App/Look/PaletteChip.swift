import KeyboardModel
import SwiftUI

/// The colors a light goes through.
struct PaletteChip: View {
    var palette: Palette
    var custom: Tint
    var isChosen: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                LinearGradient(colors: palette.stops(custom: custom).map { Color($0) }, startPoint: .leading, endPoint: .trailing)
                    .frame(height: 30)
                    .clipShape(.capsule)
                    .padding(isChosen ? 4 : 0)
                    .overlay { if isChosen { Capsule().strokeBorder(.primary, lineWidth: 2.5) } }
                Text(palette.title).font(.footnote)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(palette.title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
