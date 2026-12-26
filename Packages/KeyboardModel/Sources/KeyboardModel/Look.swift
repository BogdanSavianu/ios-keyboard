import KeyboardCore

/// How the keys are built and how they take the light. The keys' pictures, the shader and the contrast test all use these.
public enum Look {
    /// How far the flat top of a key is inside its outline, in points. What is around it are the key's sides, seen from above.
    public struct Shape: Hashable, Sendable {
        public var side, top, bottom: Double
        /// How much less round the flat top is than the outline.
        public var cut: Double

        init(side: Double, top: Double, bottom: Double, cut: Double? = nil) {
            (self.side, self.top, self.bottom, self.cut) = (side, top, bottom, cut ?? side * 0.8)
        }

        /// How round the flat top is, in an outline this round.
        public func radius(in outline: Double) -> Double { max(outline - cut, 2) }
    }

    /// The share of the light each part takes, 0 to 1: the gaps around a key, its sides, its flat top, and the print on it.
    public struct Shine: Hashable, Sendable {
        public var gap, sides, cap, print: Double
    }

    public static func shape(_ material: Settings.Material, _ metrics: Metrics) -> Shape {
        let size = metrics.keyHeight / 51
        // A wide base around a flat top, deepest at the foot, as on keys that look solid and well made.
        return material == .clear
            ? Shape(side: 3.6 * size, top: 2.6 * size, bottom: 6.6 * size)
            : Shape(side: 4.8 * size, top: 2.4 * size, bottom: 8 * size)
    }

    /// The print of a key with a color of its own keeps that color: tinted, some of them could not be read.
    /// - Parameter isRing: the ring in the dark has its light in the gaps, where it is one band, and purer colors on rims and letters.
    public static func shine(_ material: Settings.Material, isDark: Bool, isColored: Bool = false, isRing: Bool = false) -> Shine {
        var shine =
            switch material {
            case .solid: Shine(gap: 0.95, sides: 0.3, cap: 0.05, print: 0.55)
            case .clearEdges: Shine(gap: 0.8, sides: 0.92, cap: 0.06, print: 0.6)
            case .clear: Shine(gap: 0.7, sides: 0.85, cap: isDark ? 0.3 : 0.36, print: 0.2)
            }
        if !isDark { shine.print *= 0.7 }
        if isRing, isDark {
            shine.gap *= 1.4
            if material == .clearEdges { shine.sides = 0.8 }
            // The top stays dark.
            if material != .clear { (shine.cap, shine.print) = (0.02, 0.7) }
        }
        if isColored { (shine.cap, shine.print) = (min(shine.cap, 0.2), 0) }
        return shine
    }

    /// The same for one key of a look, with less of the light on its print, and then on its top, where it could not be read any more:
    /// blue light on blue keys, or red on coral ones.
    public static func shine(
        _ material: Settings.Material, _ colors: KeyColors, on theme: Theme, isColored: Bool, light: LightSettings
    ) -> Shine {
        let full = shine(material, isDark: theme.isDark, isColored: isColored, isRing: light.press == .ring)
        // White is the key that was pressed.
        let lights = light.palette.stops(custom: light.color) + [.white]
        let needed = min(colors.cap.contrast(with: colors.legend) * 0.85, 4.5)
        func isReadable(_ shine: Shine) -> Bool {
            lights.allSatisfy { light in
                [0.5, 1].allSatisfy {
                    let seen = seen(colors, on: theme.plate, opacity: opacity(material), shine: shine, light: light, amount: $0, isDark: theme.isDark)
                    return seen.cap.contrast(with: seen.legend) >= needed
                }
            }
        }
        var shine = full
        for (print, cap) in [(1, 1), (0.75, 1), (0.5, 1), (0.25, 1), (0, 1), (0, 0.5), (0, 0.2)] {
            (shine.print, shine.cap) = (full.print * print, full.cap * cap)
            if isReadable(shine) { break }
        }
        return shine
    }

    /// How solid the top of a key is.
    public static func opacity(_ material: Settings.Material) -> Double { material == .clear ? 0.5 : 1 }

    /// How far the light's color goes toward white in dark mode, and toward black in light mode, before it tints a print. Deep
    /// blue on dark keys, and yellow on white ones, could not be read.
    public static let printLift = 0.42

    /// What the eye gets with this much light on a key: its top and its print. The shader does the same.
    public static func seen(
        _ colors: KeyColors, on board: Tint, opacity: Double, shine: Shine, light: Tint, amount: Double, isDark: Bool
    ) -> KeyColors {
        KeyColors(
            cap: board.mixed(with: colors.cap, opacity).mixed(with: light, shine.cap * amount),
            legend: colors.legend.mixed(with: light.mixed(with: isDark ? .white : .black, printLift), shine.print * amount))
    }
}
