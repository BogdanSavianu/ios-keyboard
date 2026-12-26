import KeyboardModel
import KeyboardViews
import SwiftUI

/// The colors a light goes through.
struct PaletteKey: View {
    var palette: Palette
    var custom: Tint
    var isChosen: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                LinearGradient(colors: palette.stops(custom: custom).map { Color($0) }, startPoint: .leading, endPoint: .trailing)
                    .frame(height: 22)
                    .clipShape(.rect(cornerRadius: 5))
                    .padding(.horizontal, 3)
                Text(palette.title).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .buttonStyle(KeyStyle(isOn: isChosen, size: .small))
        .accessibilityLabel(palette.title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
