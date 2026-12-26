import SwiftUI

/// What the lines and colors on the map are.
struct TapLegend: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { parts }
            VStack(alignment: .leading, spacing: 6) { parts }
        }
        .font(.footnote)
        .foregroundStyle(Color(white: 0.3))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var parts: some View {
        part("Your taps") { Circle().fill(TapPicture.heat).frame(width: 12, height: 12) }
        part("The key you see") { RoundedRectangle(cornerRadius: 3.5).strokeBorder(TapPicture.key, lineWidth: 1.5).frame(width: 13, height: 15) }
        part("Your border") { Capsule().fill(TapPicture.border).frame(width: 16, height: 2) }
        part("Belongs to a neighbor") { RoundedRectangle(cornerRadius: 3.5).fill(TapPicture.overlap.opacity(0.75)).frame(width: 13, height: 15) }
    }

    private func part(_ title: LocalizedStringKey, @ViewBuilder _ picture: () -> some View) -> some View {
        HStack(spacing: 6) {
            picture()
            Text(title)
        }
    }
}
