import KeyboardModel
import SwiftUI

/// What the plates, keys and displays of the app are made of, by day and by night.
struct Plastic {
    /// What the keys stand in.
    var plate: Tint
    /// The side of a key, from its upper edge to its lower one, and its top.
    var side: [Color], top: [Color]
    /// The light on an upper edge, and the shadow in what lies deeper.
    var edge: Color, hollow: Color
    /// A light that is off.
    var unlit: Color
    var shadow: Color

    static let light = Plastic(
        plate: Tint(0xDFE1E7), side: [Color(Tint(0xE9EAEE)), Color(Tint(0xC9CCD5))], top: [.white, Color(Tint(0xF4F4F7))], edge: .white, hollow: .black.opacity(0.2),
        unlit: Color(Tint(0xC2C5CE)), shadow: .black.opacity(0.28))
    static let dark = Plastic(
        plate: Tint(0x0D0E10), side: [Color(Tint(0x26282D)), Color(Tint(0x141518))], top: [Color(Tint(0x34373D)), Color(Tint(0x2A2C31))], edge: .white.opacity(0.09), hollow: .black,
        unlit: Color(Tint(0x4A4D55)), shadow: .black.opacity(0.6))
}

extension ColorScheme {
    var plastic: Plastic { self == .dark ? .dark : .light }
}

extension EnvironmentValues {
    /// The colors of the keys that are on: those of the look one wears, or changes.
    @Entry var glow = LightSettings()
}

extension LightSettings {
    /// - Parameter share: where it is among the others, 0 to 1.
    func glow(_ share: Double, _ scheme: ColorScheme) -> Color {
        let color = color(ofLevel: share)
        // Yellow or white would be lost on a white key.
        return Color(scheme == .dark ? color : color.mixed(with: .black, max(color.luminance - 0.35, 0) * 0.55))
    }
}
