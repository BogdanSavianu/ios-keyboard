import SwiftUI

struct Chip: View {
    var title: String
    var isChosen: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isChosen ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isChosen ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                .background(isChosen ? AnyShapeStyle(.primary) : AnyShapeStyle(.fill.tertiary), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
