import KeyboardModel
import SwiftUI

/// The name of the look in the middle, and where it is among the others.
struct LookTitle: View {
    var gallery: [Style]
    var shown: Style

    var body: some View {
        VStack(spacing: 10) {
            Text(shown.name)
                .font(.title.bold())
                .contentTransition(.opacity)
                .animation(.smooth(duration: 0.25), value: shown.id)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                ForEach(gallery) { style in
                    Circle()
                        .fill(.primary)
                        .opacity(style.id == shown.id ? 1 : 0.25)
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityHidden(true)
        }
    }
}
