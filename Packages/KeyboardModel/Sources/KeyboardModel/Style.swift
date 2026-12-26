import Foundation
import KeyboardCore

/// How a keyboard looks: its case, the shape of its keys, their colors, what is printed on them, and its light. The app calls it a look.
/// It never says where a key is: keys don't move.
public struct Style: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// Of one's own look: the one of ours it was copied from.
    public var origin: String?
    public var form = KeyForm.flat
    public var material = Settings.Material.solid
    public var lettering = Lettering.rounded
    /// Capitals on the keys whatever shift does, as on real ones. None of ours begins with them. (Until 2026-12-26 it was saved as `isCapital`,
    /// and four looks did.)
    public var alwaysCapitals = false
    /// Around the keys and between them.
    public var spacing = Spacing()
    /// Without one, the keys lie on what iOS draws.
    public var housing: Housing?
    /// A knob beside the suggestions, for the volume.
    public var hasKnob = false
    /// What is seen between the keys.
    public var plate: Tint?
    /// Without a plate of its own: whether it is for the dark. One for both is for the light in light mode.
    public var isNight = true, isBoth = false
    public var letters: KeyColors
    public var sides: KeyColors
    /// The same in light mode, where they are others then.
    public var lettersInLight, sidesInLight: KeyColors?
    /// Whether one that is another in light mode follows the phone.
    public var mode = Mode.automatic
    public var paint: Paint?
    /// Single keys, by name (`Theme.name(of:on:)`).
    public var keys: [String: KeyColors] = [:]
    /// Keys made by hand, by the same names, in place of a cap and without a print. What is drawn is `artisan(on:)`.
    public var artisans: [String: Artisan] = [:]
    public var light = LightSettings()

    public init(id: String, name: String, letters: KeyColors, sides: KeyColors) {
        (self.id, self.name, self.letters, self.sides) = (id, name, letters, sides)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, origin, form, material, lettering, alwaysCapitals, spacing, housing, hasKnob, plate, isNight, isBoth, letters, sides
        case lettersInLight, sidesInLight, mode, paint, keys, artisans, light, isDifference
    }

    /// Of a look of ours that was changed only what is different is kept: the rest follows when we change it. One's own is kept whole.
    public func encode(to encoder: any Encoder) throws {
        let made = Style.made.first { $0.id == id }
        var values = encoder.container(keyedBy: CodingKeys.self)
        func write<T: Encodable & Equatable>(_ key: CodingKeys, _ part: KeyPath<Style, T>) throws {
            if made?[keyPath: part] != self[keyPath: part] { try values.encode(self[keyPath: part], forKey: key) }
        }
        try values.encode(id, forKey: .id)
        try values.encode(made != nil, forKey: .isDifference)
        try write(.name, \.name)
        try write(.origin, \.origin)
        try write(.form, \.form)
        try write(.material, \.material)
        try write(.lettering, \.lettering)
        try write(.alwaysCapitals, \.alwaysCapitals)
        try write(.spacing, \.spacing)
        try write(.housing, \.housing)
        try write(.hasKnob, \.hasKnob)
        try write(.plate, \.plate)
        try write(.isNight, \.isNight)
        try write(.isBoth, \.isBoth)
        try write(.letters, \.letters)
        try write(.sides, \.sides)
        try write(.lettersInLight, \.lettersInLight)
        try write(.sidesInLight, \.sidesInLight)
        try write(.mode, \.mode)
        try write(.paint, \.paint)
        try write(.keys, \.keys)
        try write(.artisans, \.artisans)
        try write(.light, \.light)
    }

    /// Each part falls back alone, as in `Settings`.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        origin = try? values.decodeIfPresent(String.self, forKey: .origin)
        let standard = (Style.made + [.day]).first { [id, origin] in $0.id == id || $0.id == origin } ?? .night
        if origin == Style.day.id { origin = Style.night.id }
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? values.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let isDifference = read(.isDifference, false)
        /// Where all is written, nothing written means there is none.
        func part<T: Decodable>(_ key: CodingKeys, _ original: T?) -> T? {
            isDifference && !values.contains(key) ? original : try? values.decodeIfPresent(T.self, forKey: key)
        }
        name = read(.name, standard.name)
        form = read(.form, standard.form)
        material = read(.material, standard.material)
        lettering = read(.lettering, standard.lettering)
        alwaysCapitals = read(.alwaysCapitals, standard.alwaysCapitals)
        spacing = read(.spacing, standard.spacing)
        housing = part(.housing, standard.housing)
        hasKnob = read(.hasKnob, standard.hasKnob)
        plate = part(.plate, standard.plate)
        // Chosen before a case could be another one in the dark: it is what was chosen there too.
        if isDifference, values.contains(.plate), !values.contains(.housing) { housing?.inDark = nil }
        isNight = read(.isNight, standard.isNight)
        isBoth = read(.isBoth, isDifference && standard.isBoth)
        letters = read(.letters, standard.letters)
        sides = read(.sides, standard.sides)
        (lettersInLight, sidesInLight) = (part(.lettersInLight, standard.lettersInLight), part(.sidesInLight, standard.sidesInLight))
        mode = read(.mode, standard.mode)
        paint = part(.paint, standard.paint)
        keys = read(.keys, standard.keys)
        // Until it got pastel, Taffy's space bar was dark blue. It was saved with any other key that was changed.
        let isOld = keys["space"] == KeyColors(cap: Tint(0x12405F), legend: .white)
        if standard.id == Style.taffy.id, isOld { keys["space"] = standard.keys["space"] }
        // The firefly took the axolotl's place, and the dragon the lion's.
        let newer = ["axolotl": Artisan.firefly, "guardian": .dragon]
        artisans = part(.artisans, standard.artisans.mapValues(\.rawValue))?
            .compactMapValues { newer[$0] ?? Artisan(rawValue: $0) } ?? [:]
        light = read(.light, standard.light)
    }

    /// Whether light falls on it, or has to shine through it.
    public var isDark: Bool { plate.map { $0.luminance < 0.18 } ?? isNight }

    /// Whether it is another one in light mode.
    public var hasModes: Bool { isBoth || lettersInLight != nil || sidesInLight != nil || housing?.inDark != nil }

    /// - Parameter inDark: whether the phone is dark.
    func isSeenDark(_ inDark: Bool) -> Bool { mode == .automatic ? inDark : mode == .dark }

    /// As it is seen, with one color for each thing.
    public func seen(inDark: Bool) -> Style {
        guard hasModes else { return self }
        var seen = self
        (seen.mode, seen.isBoth, seen.lettersInLight, seen.sidesInLight) = (.automatic, false, nil, nil)
        seen.housing?.inDark = nil
        let inDark = isSeenDark(inDark)
        if isBoth { seen.isNight = inDark }
        if !inDark {
            (seen.letters, seen.sides) = (lettersInLight ?? letters, sidesInLight ?? sides)
        } else if let dark = housing?.inDark {
            seen.housing?.color = dark.color
            seen.plate = dark.plate
        }
        return seen
    }

    /// The space there really is. The edge of a case is always seen.
    public var room: Spacing {
        guard housing != nil else { return spacing }
        let least = 0.8
        return Spacing(margin: max(spacing.margin, least + (Spacing.usualMargin - least) * spacing.margin), gaps: spacing.gaps)
    }

    /// The round glass keys of a typewriter have no cap that another could take the place of. What was chosen before stays, for another shape.
    public var takesArtisans: Bool { form != .circle }

    /// - Parameter name: a key, as `Theme.name(of:on:)` has it.
    public func artisan(on name: String) -> Artisan? { takesArtisans ? artisans[name] : nil }
}

extension Style {
    /// For a look that is another one in light mode.
    public enum Mode: String, Codable, CaseIterable, Sendable {
        case automatic, light, dark

        public var title: String {
            switch self {
            case .automatic: "Automatic"
            case .light: "Light"
            case .dark: "Dark"
            }
        }
    }
}

/// The shape of a key's cap.
public enum KeyForm: String, Codable, CaseIterable, Sendable {
    case flat, sculpted, round, low, circle

    public var title: String {
        switch self {
        case .flat: "Flat"
        case .sculpted: "Sculpted"
        case .round: "Round"
        case .low: "Low"
        case .circle: "Circles"
        }
    }

    /// How much of the gaps around it a key fills. Real keys nearly touch at the foot. The touch areas don't change.
    var fill: Double {
        switch self {
        case .flat, .circle: 0
        case .low: 0.25
        case .sculpted, .round: 0.55
        }
    }

    /// What is drawn for a key with this frame.
    /// - Parameter narrowest: the width of a letter's key.
    public func drawn(_ frame: Rect, _ metrics: Metrics, narrowest: Double) -> Rect {
        if self == .circle {
            // A letter is round, a longer key a pill of the same height.
            let size = min(narrowest, frame.height)
            let width = frame.width < size * 1.35 ? size : frame.width
            return Rect(x: frame.midX - width / 2, y: frame.midY - size / 2, width: width, height: size)
        }
        guard fill > 0 else { return frame }
        // Rows are further apart than keys: they get closer until the gaps are alike.
        let across = metrics.keyGap * fill
        let along = min(max(metrics.rowGap - (metrics.keyGap - across), 0), metrics.rowGap * 0.75)
        return Rect(x: frame.x - across / 2, y: frame.y - along / 2, width: frame.width + across, height: frame.height + along)
    }

    /// - Parameters height: of what is drawn; usual: of what is drawn for a letter.
    public func radius(_ height: Double, usual: Double, _ metrics: Metrics) -> Double {
        let share = min(height / usual, 1)
        return switch self {
        case .flat: metrics.cornerRadius * share
        case .sculpted: 6 * share
        case .round: 8 * share
        case .low: 10.5 * share
        case .circle: height / 2
        }
    }

    /// How far the flat top is inside the outline.
    public func shape(_ material: Settings.Material, _ metrics: Metrics) -> Look.Shape {
        let size = metrics.keyHeight / 51
        return switch self {
        case .flat: Look.shape(material, metrics)
        case .sculpted: Look.Shape(side: 5.4 * size, top: 2.6 * size, bottom: 10.5 * size, cut: 1)
        case .round: Look.Shape(side: 5.6 * size, top: 3.2 * size, bottom: 10.5 * size, cut: 0.5)
        case .low: Look.Shape(side: 1.3 * size, top: 0.9 * size, bottom: 3.4 * size)
        case .circle: Look.Shape(side: 3 * size, top: 3 * size, bottom: 3 * size, cut: 3 * size)
        }
    }

    /// How large letters are printed, beside those on flat keys, which have the most room.
    public var printSize: Double {
        switch self {
        case .flat, .low: 1
        case .sculpted, .round: 0.84
        case .circle: 0.8
        }
    }
}

/// The type the keys are printed in.
public enum Lettering: String, Codable, CaseIterable, Sendable {
    case rounded, plain, typewriter

    public var title: String {
        switch self {
        case .rounded: "Rounded"
        case .plain: "Plain"
        case .typewriter: "Typewriter"
        }
    }
}

/// What the keys stand in.
public struct Housing: Codable, Hashable, Sendable {
    public enum Finish: String, Codable, CaseIterable, Sendable {
        case matte, metal, wood, layers

        public var title: String {
            switch self {
            case .matte: "Matte"
            case .metal: "Metal"
            case .wood: "Wood"
            case .layers: "Layers"
            }
        }

        /// Waves and wood are no place for rows of small holes.
        public var takesHoles: Bool { self == .matte || self == .metal }
    }

    public var color: Tint
    public var finish = Finish.matte
    /// Light along its lower edge, from left to right.
    public var strip: [Tint] = []
    public var hasScrews = false
    /// Small ones around the keys and the words, and whether the light goes through them.
    public var hasHoles = false, lightsHoles = true
    /// It is happy to see you.
    public var smiles = false
    /// What it is instead while the phone is dark, where a white one would shine, with what is seen between the keys then.
    public var inDark: Dark?

    public struct Dark: Codable, Hashable, Sendable {
        public var color, plate: Tint
    }

    public init(_ color: Tint, _ finish: Finish = .matte) { (self.color, self.finish) = (color, finish) }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        color = try values.decode(Tint.self, forKey: .color)
        finish = (try? values.decode(Finish.self, forKey: .finish)) ?? .matte
        strip = (try? values.decode([Tint].self, forKey: .strip)) ?? []
        hasScrews = (try? values.decode(Bool.self, forKey: .hasScrews)) ?? false
        hasHoles = (try? values.decode(Bool.self, forKey: .hasHoles)) ?? false
        lightsHoles = (try? values.decode(Bool.self, forKey: .lightsHoles)) ?? true
        smiles = (try? values.decode(Bool.self, forKey: .smiles)) ?? false
        inDark = try? values.decodeIfPresent(Dark.self, forKey: .inDark)
    }

    /// Whether they are there: a choice stays while another finish is tried.
    public var showsHoles: Bool { hasHoles && finish.takesHoles }

    /// What can be read on it: its own color, very dark or very light.
    public var ink: Tint {
        let (dark, light) = (color.mixed(with: .black, 0.82), color.mixed(with: .white, 0.9))
        return dark.contrast(with: color) >= light.contrast(with: color) ? dark : light
    }
}

/// Colors given by where a key is, not by which one it is.
public struct Paint: Codable, Hashable, Sendable {
    public var colors: [Tint]
    /// How far the colors move over from the top row to the bottom one, in widths of the keyboard.
    public var slant: Double
    /// Whether they run into each other. Otherwise each key has one of them.
    public var isSmooth: Bool
    /// What is printed on the letters and on the other keys, where somebody chose it. Otherwise it is what can be read on each color.
    public var print, sidePrint: Tint?

    public init(_ colors: [Tint], slant: Double = 0, isSmooth: Bool = true) {
        (self.colors, self.slant, self.isSmooth) = (colors, slant, isSmooth)
    }

    private static let steps = 14.0

    /// - Parameters x, y: the middle of a key among the letters, 0 to 1 from the upper left.
    public func color(atX x: Double, _ y: Double) -> Tint {
        guard let first = colors.first, colors.count > 1 else { return colors.first ?? .white }
        let place = min(max((x + slant * y - min(slant, 0)) / (1 + abs(slant)), 0), 0.9999)
        guard isSmooth else { return colors[Int(place * Double(colors.count))] }
        // In steps nobody sees: keys of the same color are one picture.
        let at = (place * Self.steps).rounded() / Self.steps * Double(colors.count - 1)
        guard Int(at) < colors.count - 1 else { return colors[colors.count - 1] }
        return at < 0 ? first : colors[Int(at)].mixed(with: colors[Int(at) + 1], at - at.rounded(.down))
    }
}
