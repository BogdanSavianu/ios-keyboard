import KeyboardModel
import SwiftUI

/// What is on a key of the app: a sign, a name, and in the corner a light or what it leads to.
struct KeyFace: View {
    var title: Text
    var symbol: String?
    var corner = Corner.none
    /// All in one line, for a key as wide as the plate.
    var isLow = false

    enum Corner: Equatable {
        case none, light(isOn: Bool, share: Double)
        /// It opens a page. The word is how many there are, or whether it is on.
        case leads(String?)
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.glow) private var glow

    var body: some View {
        if isLow {
            HStack(spacing: 11) {
                sign
                title.font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                mark
            }
        } else {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top) {
                    sign
                    Spacer(minLength: 0)
                    mark
                }
                Spacer(minLength: 0)
                title.font(.subheadline.weight(.medium)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var sign: some View {
        if let symbol { Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(width: 24, height: 20, alignment: .leading).accessibilityHidden(true) }
    }

    @ViewBuilder private var mark: some View {
        switch corner {
        case .none: EmptyView()
        case .light(let isOn, let share):
            let color = glow.glow(share, scheme)
            Circle()
                .fill(isOn ? color : scheme.plastic.unlit)
                .shadow(color: isOn ? color : .clear, radius: 4)
                .frame(width: 8, height: 8)
                .padding(3)
        case .leads(let text):
            HStack(spacing: 4) {
                if let text { Text(text).monospacedDigit() }
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).accessibilityHidden(true)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }
}
