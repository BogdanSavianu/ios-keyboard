import SwiftUI

/// Which icon the app has on the Home Screen.
struct IconsPanel: View {
    @State private var shown = AppIcon.shown
    @State private var isWrong = false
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
            if isWrong { Note("The icon couldn't be changed.", isWrong: true) }
        }
    }

    private func choose(_ icon: AppIcon) {
        guard icon != shown else { return }
        // The key goes down at once. iOS then says it too.
        (shown, isWrong) = (icon, false)
        Task {
            // It also reports an error when only its message was interrupted, as by folding the phone.
            try? await icon.show()
            // Another one was tapped meanwhile.
            guard shown == icon else { return }
            (shown, isWrong) = (AppIcon.shown, AppIcon.shown != icon)
        }
    }
}
