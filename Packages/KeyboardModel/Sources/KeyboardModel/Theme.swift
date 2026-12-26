import Foundation
import KeyboardCore

/// A color as the settings keep it, 0 to 1.
public struct Tint: Codable, Hashable, Sendable {
    public var red, green, blue: Double

    public init(_ red: Double, _ green: Double, _ blue: Double) {
        (self.red, self.green, self.blue) = (red, green, blue)
    }

    public init(_ hex: UInt32) {
        self.init(Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255)
    }

    public func mixed(with other: Tint, _ share: Double) -> Tint {
        Tint(
            red + (other.red - red) * share, green + (other.green - green) * share, blue + (other.blue - blue) * share)
    }

    /// How bright it looks, as contrast is measured (WCAG).
    public var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    public func contrast(with other: Tint) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The same color where little light reaches it. Pastel plastic turns deeper there, not brown or gray: it is seen through itself.
    public var inShade: Tint {
        let plain = mixed(with: .black, 0.78)
        let (least, most) = (min(red, green, blue), max(red, green, blue))
        let pastel = min(max((least - 0.45) / 0.2, 0), 1) * min(max((most - least - 0.06) / 0.1, 0), 1)
        guard pastel > 0 else { return plain }
        func deep(_ value: Double) -> Double { 0.62 * pow(value / most, 3.4) * most }
        return plain.mixed(with: Tint(deep(red), deep(green), deep(blue)), pastel)
    }

    public static let white = Tint(1, 1, 1)
    public static let black = Tint(0, 0, 0)
}

/// One key's cap and what is printed on it.
public struct KeyColors: Codable, Hashable, Sendable {
    public var cap: Tint
    public var legend: Tint

    public init(cap: Tint, legend: Tint) {
        self.cap = cap
        self.legend = legend
    }
}

/// A look, ready to be drawn.
public struct Theme: Hashable, Sendable {
    public private(set) var style: Style
    /// What the keyboard lies on: iOS's gray, or its case.
    public private(set) var board: Tint
    public var letters: KeyColors { style.letters }
    /// Shift, delete, the globe and the other keys around the letters.
    public var sides: KeyColors { style.sides }
    public var keys: [String: KeyColors] { style.keys }
    /// Light falls on a dark keyboard and through a light one.
    public var isDark: Bool { style.isDark }

    /// - Parameter panelIsDark: whether iOS's gray is the dark one. A look without a case brings its own.
    public init(_ style: Style, panelIsDark: Bool? = nil) {
        self.style = style.material == .clear ? style.clear : style
        // As measured.
        board = style.housing?.color ?? ((panelIsDark ?? style.isDark) ? Tint(0x1D1D1D) : Tint(0xD9DADE))
    }

    /// Words above the keys lie on the board, not on keys: the same look in colors that can be read there.
    public var reading: Theme {
        let ink = style.housing?.ink ?? (board.luminance < 0.18 ? Tint(0xE2E1E6) : Tint(0x1D1F22))
        let isDark = ink.luminance > board.luminance
        let colors = KeyColors(cap: style.housing == nil && !isDark ? .white : board.mixed(with: .white, isDark ? 0.12 : 0.6), legend: ink)
        var plain = Style(id: style.id, name: style.name, letters: colors, sides: colors)
        (plain.isNight, plain.material) = (isDark, .solid)
        var theme = Theme(plain)
        theme.board = board
        return theme
    }

    /// What is seen between the keys: lighter than iOS's gray under white keys, nearly black under dark ones, where the light shows best.
    public var plate: Tint { style.plate ?? (isDark ? Tint(0x09080B) : Tint(0xE7E9ED)) }

    /// - Parameters x, y: the middle of the key among the letters, 0 to 1 from the upper left.
    public func colors(of key: Key, on layer: KeyboardLayer, x: Double = 0.5, y: Double = 0.5) -> KeyColors {
        if let own = keys[Self.name(of: key, on: layer)] { return own }
        return switch key.action {
        case .character, .space: style.colors(ofLetters: true, x: x, y: y)
        default: style.colors(ofLetters: false, x: x, y: y)
        }
    }

    /// What can be read on a color: what is usual, or white, or nearly black.
    public static func ink(on cap: Tint, usual: Tint) -> Tint {
        if usual.contrast(with: cap) >= 4.5 { return usual }
        // Large and heavy letters need no more, and white on a color is what real ones have.
        return Tint.white.contrast(with: cap) >= 3 ? .white : cap.mixed(with: .black, 0.84)
    }

    /// The light doesn't tint what is printed on such a key: with a color of its own, or light among dark ones, it could not be read.
    public func isColored(_ key: Key, on layer: KeyboardLayer, _ colors: KeyColors) -> Bool {
        keys[Self.name(of: key, on: layer)] != nil || isDark != (colors.cap.luminance < 0.18)
    }

    public static func name(of key: Key, on layer: KeyboardLayer = .letters) -> String {
        switch key.action {
        case .character(let value): value
        case .space: "space"
        case .delete: "delete"
        case .shift, .capsLock: "shift"
        case .return: "return"
        // Beside the symbols, 123 is where shift was.
        case .layer(.numbers) where layer == .symbols: "symbols"
        case .layer(.letters), .layer(.numbers): "layer"
        case .layer(.symbols): "symbols"
        case .nextKeyboard, .globeSpacer: "globe"
        case .emoji: "emoji"
        case .tool(let name): name + " tool"
        default: "other"
        }
    }

}

extension Style {
    /// Of a key without colors of its own.
    public func colors(ofLetters areLetters: Bool, x: Double, y: Double) -> KeyColors {
        let usual = areLetters ? letters : sides
        guard let paint else { return usual }
        let cap = paint.color(atX: x, y)
        return KeyColors(cap: cap, legend: (areLetters ? paint.print : paint.sidePrint) ?? Theme.ink(on: cap, usual: usual.legend))
    }

    /// The colors for see-through keys: with light behind them, the print has to stand out more.
    fileprivate var clear: Style {
        var clear = self
        let print = isDark ? Tint(0xF7F7F9) : Tint(0x1F2225)
        clear.letters.legend = print
        clear.sides = KeyColors(cap: isDark ? sides.cap.mixed(with: .black, 0.35) : sides.cap.mixed(with: .white, 0.25), legend: print)
        for (name, colors) in keys {
            let isLight = colors.cap.luminance > 0.5
            clear.keys[name] = KeyColors(
                cap: isDark && !isLight ? colors.cap.mixed(with: .black, 0.25) : colors.cap,
                legend: isDark && !isLight ? .white : Tint(0x17191B))
        }
        return clear
    }
}
