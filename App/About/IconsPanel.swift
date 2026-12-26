import SwiftUI

/// Which icon the app has on the Home Screen.
struct IconsPanel: View {
    @State private var shown = AppIcon.shown
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "App icon")
            Tiles(narrowest: size.isAccessibilitySize ? 130 : 74) {
                ForEach(Array(AppIcon.allCases.enumerated()), id: \.element) { place, icon in
                    Button { choose(icon) } label: {
                        VStack(spacing: 7) {
                            Image(icon.picture)
                                .resizable()
                                .scaledToFit()
                                .clipShape(.rect(cornerRadius: 17, style: .continuous))
                                .frame(maxWidth: 76)
                            Text(icon.title).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(KeyStyle(isOn: shown == icon, share: Double(place) / Double(AppIcon.allCases.count - 1), size: .small))
                    .accessibilityLabel(icon.title)
                    .accessibilityAddTraits(shown == icon ? .isSelected : [])
                }
            }
        }
    }

    /// Also the one that is down already: if iOS didn't take it, one tries again.
    private func choose(_ icon: AppIcon) {
        shown = icon
        Task { await icon.show() }
    }
}
