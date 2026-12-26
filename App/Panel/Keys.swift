import SwiftUI

/// A key that switches something on and off.
struct KeySwitch: View {
    var title: LocalizedStringKey
    var symbol: String
    @Binding var isOn: Bool
    /// Where its color is among those of the look, 0 to 1.
    var share = 0.5
    var isLow = false

    var body: some View { Toggle(title, isOn: $isOn).toggleStyle(Style(title: title, symbol: symbol, share: share, isLow: isLow)) }

    private struct Style: ToggleStyle {
        var title: LocalizedStringKey
        var symbol: String
        var share: Double
        var isLow: Bool

        func makeBody(configuration: Configuration) -> some View {
            Button { configuration.isOn.toggle() } label: {
                KeyFace(title: Text(title), symbol: symbol, corner: .light(isOn: configuration.isOn, share: share), isLow: isLow)
            }
            .buttonStyle(KeyStyle(isOn: configuration.isOn, share: share, size: isLow ? .low : .usual))
            .accessibilityRepresentation { Toggle(title, isOn: configuration.$isOn) }
        }
    }
}

/// A key that opens a page.
struct KeyLink<Page: View>: View {
    var title: LocalizedStringKey
    var symbol: String?
    var value: String?
    var isLow = false
    @ViewBuilder var page: () -> Page

    var body: some View {
        NavigationLink(destination: page) { KeyFace(title: Text(title), symbol: symbol, corner: .leads(value), isLow: isLow) }
            .buttonStyle(KeyStyle(size: isLow ? .low : .usual))
            .accessibilityLabel(Text(title))
            .accessibilityValue(value ?? "")
    }
}

/// A key that does something at once.
struct KeyButton: View {
    var title: LocalizedStringKey
    var symbol: String?
    var isDestructive = false
    var isLow = true
    var action: () -> Void

    var body: some View {
        Button(role: isDestructive ? .destructive : nil, action: action) {
            KeyFace(title: Text(title).foregroundStyle(isDestructive ? Color.red : .primary), symbol: symbol, isLow: isLow)
        }
        .buttonStyle(KeyStyle(size: isLow ? .low : .usual))
    }
}

/// Small keys, one of which stays down, as on an old radio.
struct KeyChoices<Value: Hashable>: View {
    var values: [Value]
    @Binding var chosen: Value
    var title: (Value) -> String

    var body: some View {
        ForEach(Array(values.enumerated()), id: \.element) { place, value in
            Button { chosen = value } label: {
                let title = title(value)
                // A single word is made smaller, not cut in two.
                Text(title).font(.footnote.weight(.semibold)).lineLimit(title.contains(" ") ? 2 : 1).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            }
            .buttonStyle(KeyStyle(isOn: chosen == value, share: values.count < 2 ? 0.5 : Double(place) / Double(values.count - 1), size: .small))
            .accessibilityAddTraits(chosen == value ? .isSelected : [])
        }
    }
}
