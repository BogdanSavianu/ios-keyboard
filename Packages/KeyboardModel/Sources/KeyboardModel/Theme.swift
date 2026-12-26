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

/// The colors of a whole keyboard. Any key can have its own, by name (`Theme.name(of:on:)`).
public struct Theme: Codable, Hashable, Sendable {
    public var board: Tint
    public var letters: KeyColors
    /// Shift, delete, the globe and the other keys around the letters.
    public var sides: KeyColors
    public var keys: [String: KeyColors]
    /// Light falls on a dark keyboard and through a light one.
    public var isDark: Bool

    public init(board: Tint, letters: KeyColors, sides: KeyColors, keys: [String: KeyColors] = [:], isDark: Bool) {
        self.board = board
        self.letters = letters
        self.sides = sides
        self.keys = keys
        self.isDark = isDark
    }

    public func colors(of key: Key, on layer: KeyboardLayer) -> KeyColors {
        if let own = keys[Self.name(of: key, on: layer)] { return own }
        return switch key.action {
        case .character, .space: letters
        default: sides
        }
    }

    public func isColored(_ key: Key, on layer: KeyboardLayer) -> Bool { keys[Self.name(of: key, on: layer)] != nil }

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

    /// Amber space, coral return, and a teal key in the corner.
    private static let accents = [
        "space": KeyColors(cap: Tint(0xF3BB5C), legend: Tint(0x3A2A08)),
        "return": KeyColors(cap: Tint(0xE85C4A), legend: .white),
        "layer": KeyColors(cap: Tint(0x17907A), legend: .white),
    ]

    /// The board is not ours: it is what iOS puts behind a keyboard, as measured, and the keys lie right on it.
    public static func standard(dark: Bool, accents: Bool, material: Settings.Material = .clearEdges) -> Theme {
        var theme =
            dark
            ? Theme(
                board: Tint(0x1D1D1D), letters: KeyColors(cap: Tint(0x222128), legend: Tint(0xE2E1E6)),
                sides: KeyColors(cap: Tint(0x222128), legend: Tint(0xE2E1E6)), isDark: true)
            : Theme(
                board: Tint(0xD9DADE), letters: KeyColors(cap: .white, legend: Tint(0x1D1F22)),
                sides: KeyColors(cap: Tint(0xF1F2F5), legend: Tint(0x1D1F22)), isDark: false)
        if accents { theme.keys = Self.accents }
        return material == .clear ? theme.clear : theme
    }

    /// The colors for see-through keys: with light behind them, the print has to stand out more.
    private var clear: Theme {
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
