import KeyboardCore

/// How the keys are built and how they take the light. The keys' pictures, the shader and the contrast test all use these.
public enum Look {
    /// How far the flat top of a key is inside its outline, in points. What is around it are the key's sides, seen from above.
    public struct Shape: Hashable, Sendable {
        public var side, top, bottom: Double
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
