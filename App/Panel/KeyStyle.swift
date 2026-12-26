import KeyboardModel
import SwiftUI

/// The buttons of the app are keys: they go down under the finger. One that is on stays down, and light comes out around it.
struct KeyStyle: ButtonStyle {
    var isOn = false
    /// Where its color is among those of the look, 0 to 1.
    var share = 0.5
    var size = Size.usual

    enum Size {
        case usual, low, small
        var height: Double { switch self { case .usual: 70; case .low: 52; case .small: 48 } }
        var radius: Double { self == .small ? 10 : 12 }
        /// How much of its side is seen under its top.
        var side: Double { self == .small ? 6 : 7.5 }
        var insets: EdgeInsets {
            self == .small ? EdgeInsets(top: 4, leading: 3, bottom: 4, trailing: 3) : EdgeInsets(top: 9, leading: 11, bottom: 9, trailing: 11)
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(Cap(isOn: isOn, isPressed: configuration.isPressed, share: share, size: size))
            .sensoryFeedback(.impact(flexibility: .solid, intensity: 0.6), trigger: configuration.isPressed) { _, isPressed in isPressed }
    }
}

private struct Cap: ViewModifier {
    var isOn: Bool
    var isPressed: Bool
    var share: Double
    var size: KeyStyle.Size
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glow) private var glow
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let plastic = scheme.plastic
        let light = glow.glow(share, scheme)
        let isLit = isOn && isEnabled
        // Its foot stays where it is.
        let down = isPressed ? 4 : isOn ? 2.5 : 0
        content
            .opacity(isEnabled ? 1 : 0.35)
            .padding(size.insets)
            .frame(maxWidth: .infinity, minHeight: size.height - size.side - 3, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: size.radius - 3, style: .continuous)
                    .fill(LinearGradient(colors: plastic.top, startPoint: .top, endPoint: .bottom).shadow(.inner(color: plastic.edge, radius: 0, y: 1)))
                    .overlay { if isLit { RoundedRectangle(cornerRadius: size.radius - 3, style: .continuous).fill(light.opacity(scheme == .dark ? 0.1 : 0.07)) } }
            }
            .padding(EdgeInsets(top: 3 + down, leading: 3.5, bottom: size.side - down, trailing: 3.5))
            .background {
                let side = RoundedRectangle(cornerRadius: size.radius, style: .continuous)
                side
                    .fill(LinearGradient(colors: isLit ? [light, light] : plastic.side, startPoint: .top, endPoint: .bottom))
                    .shadow(color: isLit ? light.opacity(0.75) : plastic.shadow, radius: isLit ? 6 : 1, y: isLit ? 0 : 1.5)
                    .padding(.top, down)
            }
            .contentShape(.rect(cornerRadius: size.radius))
            .foregroundStyle(Color.primary)
            .animation(.snappy(duration: 0.13), value: down)
            .animation(.smooth(duration: 0.18), value: isLit)
    }
}

/// A key as small as its word, for what is rarely needed.
struct SmallKeyStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let plastic = scheme.plastic
        let down = configuration.isPressed ? 1.5 : 0
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(LinearGradient(colors: plastic.top, startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 8, style: .continuous))
            .offset(y: down)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(plastic.side[1]).shadow(color: plastic.shadow, radius: 1, y: 1).offset(y: 2.5)
            }
            .contentShape(.rect.inset(by: -10))
            .animation(.snappy(duration: 0.13), value: down)
    }
}
