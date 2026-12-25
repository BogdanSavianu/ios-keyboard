import Foundation

/// Everything the app lets you choose. The app writes it, the keyboard reads it.
public struct Settings: Codable, Hashable, Sendable {
    public enum Appearance: String, Codable, CaseIterable, Sendable {
        case automatic, light, dark

        public var title: String {
            switch self {
            case .automatic: "Automatic"
            case .light: "Light"
            case .dark: "Dark"
            }
        }
    }

    /// When the open phone shows the keys in two halves.
    public enum Split: String, Codable, CaseIterable, Sendable {
        case never, turned, open

        public var title: String {
            switch self {
            case .never: "Never"
            case .turned: "Open and turned"
            case .open: "Always when open"
            }
        }
    }

    /// What the keys are made of, and so how much of the light comes through them.
    public enum Material: String, Codable, CaseIterable, Sendable {
        case solid, clearEdges, clear

        public var title: String {
            switch self {
            case .solid: "Solid"
            case .clearEdges: "Clear edges"
            case .clear: "See-through"
            }
        }
    }

    public var light = LightSettings()
    public var material = Material.clearEdges
    public var appearance = Appearance.automatic
    /// Space, return and one more key in their own colors.
    public var accentKeys = false
    public var spacing = Spacing()
    public var split = Split.turned
    public var sound = true
    public var capitalizes = true
    public var doubleSpacePeriod = true
    public var smartPunctuation = true
    /// Goes up each time the recent emoji are cleared in the app. The keyboard keeps them, where the app can't reach.
    public var emojiClears = 0

    public init() {}

    /// Settings saved by an older version miss what came later, and one from a newer one may hold a choice this one doesn't know:
    /// each field falls back alone.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? values.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let standard = Settings()
        light = read(.light, standard.light)
        material = read(.material, standard.material)
        // Settings from before the keys were drawn anew have no `accentKeys`. Solid was what everybody had: they get the new look.
        if !values.contains(.accentKeys), material == .solid { material = standard.material }
        appearance = read(.appearance, standard.appearance)
        accentKeys = read(.accentKeys, standard.accentKeys)
        spacing = read(.spacing, standard.spacing)
        split = read(.split, standard.split)
        sound = read(.sound, standard.sound)
        capitalizes = read(.capitalizes, standard.capitalizes)
        doubleSpacePeriod = read(.doubleSpacePeriod, standard.doubleSpacePeriod)
        smartPunctuation = read(.smartPunctuation, standard.smartPunctuation)
        emojiClears = read(.emojiClears, standard.emojiClears)
    }

    public func isSplit(_ posture: Posture) -> Bool {
        switch split {
        case .never: false
        case .turned: posture == .openTurned
        case .open: posture == .open || posture == .openTurned
        }
    }
}
