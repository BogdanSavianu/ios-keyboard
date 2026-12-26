import SwiftUI

/// A switch as a capsule, filled while it is on.
struct ChipToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label.chip(isOn: configuration.isOn) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

extension View {
    func chip(isOn: Bool = false) -> some View {
        // Colors, not styles like `.fill`: in the label of a menu those come out white.
        foregroundStyle(isOn ? Color(.systemBackground) : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(isOn ? Color.primary : Color(.systemFill), in: .rect(cornerRadius: 22))
            .contentShape(.rect(cornerRadius: 22))
    }
}
