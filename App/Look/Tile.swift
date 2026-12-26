import SwiftUI

/// A key with a picture, one of a few that are to choose from.
struct Tile<Picture: View>: View {
    var title: String
    var isChosen: Bool
    /// Where its color is among those of the look, 0 to 1.
    var share = 0.4
    var action: () -> Void
    @ViewBuilder var picture: Picture

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                picture.frame(height: 54)
                Text(title).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.top, 5)
        }
        .buttonStyle(KeyStyle(isOn: isChosen, share: share, size: .small))
        .accessibilityLabel(title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// As many beside each other as fit.
struct Tiles<Content: View>: View {
    var narrowest = 84.0
    @ViewBuilder var content: Content

    var body: some View { LazyVGrid(columns: [GridItem(.adaptive(minimum: narrowest), spacing: 7)], spacing: 7) { content }.sunken() }
}
