import KeyboardCore

/// How much of the light passes through a key, and its shape. The caps are drawn once with these; only the light under them
/// moves.
public enum Look {
    public struct Opacity: Hashable, Sendable {
        /// The flat top of a key, its sides, and the print on it, from 0, clear, to 1, solid.
        public var cap, sides, legend: Double
    }

    /// How a key is built, in points: how far its sides go beyond its frame into the gaps, and how far the flat top is inside
    /// them.
    public struct Shape: Hashable, Sendable {
        public var spread, side, top, bottom: Double
    }

    /// A key with a color of its own is more solid, or strong light washes out its print. The light shows around it.
    public static func opacity(_ material: Settings.Material, isDark: Bool, isColored: Bool = false) -> Opacity {
        switch material {
        case .solid:
            isColored ? Opacity(cap: 0.93, sides: 0.5, legend: 1)
                : isDark ? Opacity(cap: 0.86, sides: 0.45, legend: 0.76) : Opacity(cap: 0.88, sides: 0.5, legend: 0.92)
        case .clearEdges:
            isColored ? Opacity(cap: 0.93, sides: 0.34, legend: 1)
                : isDark ? Opacity(cap: 0.82, sides: 0.2, legend: 0.76) : Opacity(cap: 0.85, sides: 0.24, legend: 0.92)
        case .clear: Opacity(cap: isColored ? 0.7 : 0.5, sides: isDark ? 0.2 : 0.24, legend: 1)
        }
    }

    /// Under see-through keys the light is dimmed: any brighter, and the letters are lost in it.
    public static func brightest(_ material: Settings.Material) -> Double { material == .clear ? 0.65 : 1 }

    /// Clear sides are wide, and nearly close the gaps, so the light has something to shine through.
    public static func shape(_ material: Settings.Material, _ metrics: Metrics) -> Shape {
        switch material {
        case .solid: Shape(spread: 0, side: 1.8, top: 1.2, bottom: 3)
        case .clearEdges, .clear:
            Shape(spread: min(metrics.keyGap, metrics.rowGap) / 2 - 0.6, side: 4.4, top: 3, bottom: 7)
        }
    }

    /// What the eye gets: the cap and its legend with this light under them.
    public static func seen(_ colors: KeyColors, on board: Tint, opacity: Opacity, light: Tint, amount: Double) -> KeyColors {
        let under = board.mixed(with: light, amount)
        return KeyColors(cap: under.mixed(with: colors.cap, opacity.cap), legend: under.mixed(with: colors.legend, opacity.legend))
    }
}
