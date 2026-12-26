/// What a press does to the light.
public enum PressEffect: String, Codable, CaseIterable, Sendable {
    case off, ripple, ring, burst, key, cross, row, heat

    public var title: String {
        switch self {
        case .off: "Off"
        case .ripple: "Ripple"
        case .ring: "Ring"
        case .burst: "Burst"
        case .key: "Single key"
        case .cross: "Crosshair"
        case .row: "Row"
        case .heat: "Heat"
        }
    }
}

/// What the light does on its own, under the presses.
public enum BackgroundEffect: String, Codable, CaseIterable, Sendable {
    case off, solid, gradient, wave, swirl, breathing, cycle, stars, rain, snake

    public var title: String {
        switch self {
        case .off: "Off"
        case .solid: "Solid"
        case .gradient: "Gradient"
        case .wave: "Wave"
        case .swirl: "Swirl"
        case .breathing: "Breathing"
        case .cycle: "Color cycle"
        case .stars: "Starlight"
        case .rain: "Rain"
        case .snake: "Snake"
        }
    }

    public var moves: Bool {
        switch self {
        case .off, .solid, .gradient: false
        default: true
        }
    }
}

public enum Palette: String, Codable, CaseIterable, Sendable {
    case spectrum, cool, sunset, ember, forest, ocean, aurora, candy, ice, white, custom

    public var title: String {
        switch self {
        case .spectrum: "Rainbow"
        case .cool: "Cool"
        case .sunset: "Sunset"
        case .ember: "Ember"
        case .forest: "Forest"
        case .ocean: "Ocean"
        case .aurora: "Aurora"
        case .candy: "Candy"
        case .ice: "Ice"
        case .white: "White"
        case .custom: "My color"
        }
    }

    /// The colors it goes through, and back to the first.
    public func stops(custom: Tint) -> [Tint] {
        switch self {
        case .spectrum: [0xFF2A3C, 0xFF8A00, 0xFFD400, 0x1EEB5A, 0x00D5FF, 0x2F62FF, 0xB036FF, 0xFF2FA8].map { Tint($0) }
        // Deep green to violet and back, without passing through red.
        case .cool: [0x0E8A3E, 0x22C25E, 0x1FD8C0, 0x3A86FF, 0x8C5BFF, 0x3A86FF, 0x1FD8C0, 0x1BA34F].map { Tint($0) }
        case .sunset: [0xFF5E3A, 0xFF9A3C, 0xFF3D81, 0x8A3DFF].map { Tint($0) }
        case .ember: [0xFF2200, 0xFF6A00, 0xFFB300, 0xFF3C00].map { Tint($0) }
        case .forest: [0x1FD65F, 0xA6E22E, 0x00B08B, 0x3DFF9E].map { Tint($0) }
        case .ocean: [0x0057FF, 0x00B7FF, 0x00F0D0, 0x3A7BFF].map { Tint($0) }
        case .aurora: [0x00FFA3, 0x00C2FF, 0x7A5CFF, 0xFF5CD6].map { Tint($0) }
        case .candy: [0xFF5FA2, 0xFFB3D9, 0xA98BFF, 0x7FE7FF].map { Tint($0) }
        case .ice: [0xBFEFFF, 0x6FC8FF, 0xFFFFFF, 0x9AD8FF].map { Tint($0) }
        case .white: [0xFFFFFF, 0xDCE6FF].map { Tint($0) }
        case .custom: [custom, custom.mixed(with: .white, 0.35), custom, custom.mixed(with: .black, 0.25)]
        }
    }
}

public struct LightSettings: Codable, Hashable, Sendable {
    public var press = PressEffect.ripple
    public var background = BackgroundEffect.off
    public var palette = Palette.spectrum
    public var color = Tint(0x7A5CFF)
    /// 0 to 1.
    public var strength = 0.85
    /// 0 to 1, a half being as designed.
    public var speed = 0.5

    public init() {}

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? values.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let standard = LightSettings()
        press = read(.press, standard.press)
        background = read(.background, standard.background)
        palette = read(.palette, standard.palette)
        color = read(.color, standard.color)
        strength = min(max(read(.strength, standard.strength), 0), 1)
        speed = min(max(read(.speed, standard.speed), 0), 1)
    }

    public var isOff: Bool { press == .off && background == .off || strength <= 0 }

    /// Twice as slow at 0, twice as fast at 1.
    var pace: Double { speed < 0.5 ? 0.5 + speed : speed * 2 }

    /// What is played: less when the phone is set to less motion, or saves its battery.
    public func played(reduceMotion: Bool, lowPower: Bool) -> LightSettings {
        var played = reduceMotion ? calm : self
        if lowPower { played.background = calm.background }
        return played
    }

    /// For people who asked the phone for less motion: keys light where they are pressed and nothing travels.
    public var calm: LightSettings {
        var calm = self
        if ![.off, .heat].contains(press) { calm.press = .key }
        switch background {
        case .off, .solid, .gradient: break
        case .breathing, .cycle, .stars, .rain, .snake: calm.background = .solid
        case .wave, .swirl: calm.background = .gradient
        }
        return calm
    }
}

extension LightSettings {
    /// Where on the wheel of colors a level is, 0 to 1. It never comes back to where it began.
    static func phase(ofLevel share: Double) -> Double { 0.36 + 0.62 * share }

    /// The same color for what is not light, as the dots around the knob.
    public func color(ofLevel share: Double) -> Tint { ColorWheel.color(at: Self.phase(ofLevel: share), of: palette.stops(custom: color)) }
}
