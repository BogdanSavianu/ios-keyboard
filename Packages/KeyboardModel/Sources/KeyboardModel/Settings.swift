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

    /// How a key feels. Named after the switches of real keyboards.
    public enum Feel: String, Codable, CaseIterable, Sendable {
        case off, silent, tactile, clicky, apple

        public var title: String {
            switch self {
            case .off: "Off"
            case .silent: "Silent switches"
            case .tactile: "Tactile switches"
            case .clicky: "Clicky switches"
            case .apple: "Like iOS"
            }
        }
    }

    public var light = LightSettings()
    public var material = Material.clearEdges
    public var appearance = Appearance.automatic
    /// Space, return and one more key in their own colors.
    public var accentKeys = false
    /// A word of one's own, small on the space bar.
    public var spaceText = ""
    public static let spaceTextLength = 10
    public var spacing = Spacing()
    public var split = Split.turned
    public var sound = true
    public var feel = Feel.silent
    /// How strong, from 0 to 1.
    public var feelStrength = 0.6
    public var capitalizes = true
    public var corrects = true
    public var suggests = true
    public var doubleSpacePeriod = true
    public var smartPunctuation = true
    /// Goes up each time the recent emoji are cleared in the app. The keyboard keeps them, where the app can't reach.
    public var emojiClears = 0
    /// The same for everything learned, and for the log. What was saved before the last time counts as gone (`KeptFile`).
    public var learningClears = 0
    public var logClears = 0
    /// Keeps a list of what autocorrect did.
    public var keepsLog = false

    /// The row of tools above the letters, and what is in it.
    public var showsTools = true
    public var tools = KeyTool.usual
    public var showsNumberRow = false
    public var showsNumbersOnLetters = true
    /// What a letter does when it is held, by the letter.
    public var hotkeys: [String: Hotkey] = [:]
    /// Keeps what was copied.
    public var clipboard = ClipboardChoice()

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
        spaceText = String(read(.spaceText, standard.spaceText).prefix(Self.spaceTextLength))
        spacing = read(.spacing, standard.spacing)
        split = read(.split, standard.split)
        sound = read(.sound, standard.sound)
        feel = read(.feel, standard.feel)
        feelStrength = read(.feelStrength, standard.feelStrength)
        capitalizes = read(.capitalizes, standard.capitalizes)
        corrects = read(.corrects, standard.corrects)
        suggests = read(.suggests, standard.suggests)
        doubleSpacePeriod = read(.doubleSpacePeriod, standard.doubleSpacePeriod)
        smartPunctuation = read(.smartPunctuation, standard.smartPunctuation)
        emojiClears = read(.emojiClears, standard.emojiClears)
        learningClears = read(.learningClears, standard.learningClears)
        logClears = read(.logClears, standard.logClears)
        keepsLog = read(.keepsLog, standard.keepsLog)
        showsTools = read(.showsTools, standard.showsTools)
        // One unknown tool of a newer version would lose the whole row.
        tools = Self.tools(from: read(.tools, standard.tools.map(\.rawValue)))
        showsNumberRow = read(.showsNumberRow, standard.showsNumberRow)
        showsNumbersOnLetters = read(.showsNumbersOnLetters, standard.showsNumbersOnLetters)
        hotkeys = read(.hotkeys, [:] as [String: Maybe<Hotkey>]).compactMapValues(\.value)
        clipboard = read(.clipboard, standard.clipboard)
    }

    static func tools(from names: [String]) -> [KeyTool] {
        var seen: Set<KeyTool> = []
        return Array(names.compactMap(KeyTool.init(rawValue:)).filter { seen.insert($0).inserted }.prefix(KeyTool.most))
    }

    /// Reads as nil what this version doesn't know, where an error would lose everything around it.
    struct Maybe<Value: Decodable>: Decodable {
        var value: Value?
        init(from decoder: any Decoder) { value = try? Value(from: decoder) }
    }

    /// Higher than every one before, also when the settings were lost in between.
    public static func nextClear(after last: Int) -> Int { max(last + 1, Int(Date.now.timeIntervalSince1970)) }

    /// What is in the row of tools, where there is room for one.
    public func tools(in posture: Posture) -> [KeyTool] { showsTools && posture != .foldedTurned ? tools : [] }

    public func isSplit(_ posture: Posture) -> Bool {
        switch split {
        case .never: false
        case .turned: posture == .openTurned
        case .open: posture == .open || posture == .openTurned
        }
    }
}
