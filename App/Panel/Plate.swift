import SwiftUI

/// Where the keys of the app stand, a little deeper than the page.
struct Plate<Content: View>: View {
    var columns = 2
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        // Very large text needs the whole width.
        KeyGrid(columns: size.isAccessibilitySize ? max(columns / 3, 1) : columns) { content }.sunken()
    }
}

extension View {
    func sunken() -> some View { modifier(Sunken()) }
}

private struct Sunken: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let plastic = scheme.plastic
        content
            .padding(7)
            .background {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(Color(plastic.plate).shadow(.inner(color: plastic.hollow, radius: 1.5, y: 1.5)))
                    .shadow(color: plastic.edge, radius: 0, y: 1)
            }
    }
}

/// A plate with its name above it, and a button that puts back this part alone, once something in it was changed.
struct Panel<Content: View>: View {
    var title: LocalizedStringKey
    var columns = 2
    var isChanged = false
    var reset: () -> Void = {}
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: title, isChanged: isChanged, reset: reset)
            Plate(columns: columns) { content }
        }
    }
}

/// A short sentence under a plate.
struct Note: View {
    var text: Text
    var isWrong: Bool

    init(_ text: LocalizedStringKey, isWrong: Bool = false) { (self.text, self.isWrong) = (Text(text), isWrong) }

    var body: some View {
        text.font(.footnote).foregroundStyle(isWrong ? Color.red : .secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
    }
}
