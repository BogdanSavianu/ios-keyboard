import SwiftUI

/// One of a few things to choose from, by its picture.
struct Tile<Picture: View>: View {
    var title: String
    var isChosen: Bool
    var action: () -> Void
    @ViewBuilder var picture: Picture

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                picture.frame(height: 54)
                Text(title).font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.top, 12)
            .padding([.horizontal, .bottom], 8)
            .frame(maxWidth: .infinity)
            .background(.fill.tertiary, in: .rect(cornerRadius: 18))
            .overlay { if isChosen { RoundedRectangle(cornerRadius: 18).strokeBorder(.primary, lineWidth: 2.5) } }
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// As many beside each other as fit.
struct Tiles<Content: View>: View {
    var narrowest = 84.0
    @ViewBuilder var content: Content

    var body: some View { LazyVGrid(columns: [GridItem(.adaptive(minimum: narrowest), spacing: 10)], spacing: 10) { content } }
}
