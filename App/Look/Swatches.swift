import KeyboardModel
import SwiftUI

/// Colors to tap, and one of one's own.
struct Swatches: View {
    @Binding var tint: Tint
    /// Not when it stands for several colors.
    var showsChoice = true

    /// From light to dark, as plastic for keys and cases comes.
    static let all: [Tint] = [
        0xF6F6F4, 0xEFE8D8, 0xF8DF7C, 0xF2B277, 0xE85C4A, 0xDE5C76, 0xF492C0, 0xB58BD8, 0x9B8AB8, 0x4AA3FF, 0x86CDEB, 0x1FB5A5, 0x97E0C4, 0x3F7D4E,
        0x12405F, 0x6B4427, 0x8E2A22, 0x55555C, 0x222128,
    ].map { Tint($0) }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 36, maximum: 48), spacing: 10)], spacing: 10) {
            ForEach(Self.all, id: \.self) { color in
                Button { tint = color } label: {
                    Circle()
                        .fill(Color(color))
                        .strokeBorder(.primary.opacity(0.18))
                        .padding(isChosen(color) ? 5 : 0)
                        .overlay { if isChosen(color) { Circle().strokeBorder(.primary, lineWidth: 2.5) } }
                        .aspectRatio(1, contentMode: .fit)
                        // Up to the next one.
                        .contentShape(.rect.inset(by: -5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(UIColor(Color(color)).accessibilityName)
                .accessibilityAddTraits(isChosen(color) ? .isSelected : [])
            }
            ColorPicker("My own color", selection: $tint.color, supportsOpacity: false)
                .labelsHidden()
                .scaleEffect(1.25)
        }
    }

    private func isChosen(_ color: Tint) -> Bool {
        showsChoice && abs(color.red - tint.red) + abs(color.green - tint.green) + abs(color.blue - tint.blue) < 0.004
    }
}
