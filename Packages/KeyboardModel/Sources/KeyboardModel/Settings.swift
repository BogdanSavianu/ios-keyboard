import Foundation
import KeyboardCore

/// Everything the app lets you choose. The app writes it, the keyboard reads it.
public struct Settings: Codable, Hashable, Sendable {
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

    /// The look, by its id.
    public var look = Style.night.id
    /// The one in light mode, by its id, where somebody chose another.
    public var lightLook: String?
    /// One's own looks, and those of ours that were changed, in place of the original.
    public var styles: [Style] = []
    /// Another look each time the keyboard opens.
    public var isCircus = false
    /// A word of one's own, small on the space bar.
    public var spaceText = ""
    public static let spaceTextLength = 10
    public var split = Split.turned
    /// How close together the letters of each half are, from 0 to 1, so that thumbs reach less far.
    public var compact = 0.0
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
    /// What a longer text takes the place of while typing, and whether those from the Settings of iOS work too.
    public var shortcuts: [Shortcut] = []
    public var usesSystemShortcuts = true
    /// Keeps what was copied.
    public var clipboard = ClipboardChoice()

    /// What it was saved by: 1 since Night and Day are one look.
    private var version = 1

    public init() {}

    /// Settings saved by an older version miss what came later, and one from a newer one may hold a choice this one doesn't know:
    /// each field falls back alone.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? values.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let standard = Settings()
        if values.contains(.look) {
            look = read(.look, standard.look)
            lightLook = read(.lightLook, nil)
            styles = read(.styles, [] as [Maybe<Style>]).compactMap(\.value)
        } else {
            try takeOver(from: decoder)
        }
        if read(.version, 0) < 1 { joinNightAndDay() }
        // Until each look had its own there was one spacing for all of them. The margin was made for keys without a case.
        enum Old: String, CodingKey { case spacing }
        if let all = try? decoder.container(keyedBy: Old.self).decodeIfPresent(Spacing.self, forKey: .spacing), all != Spacing() {
            for var style in gallery {
                style.spacing = Spacing(margin: style.housing == nil ? all.margin : style.spacing.margin, gaps: all.gaps)
                keep(style)
            }
        }
        isCircus = read(.isCircus, standard.isCircus)
        spaceText = String(read(.spaceText, standard.spaceText).prefix(Self.spaceTextLength))
        split = read(.split, standard.split)
        compact = min(max(read(.compact, standard.compact), 0), 1)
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
        shortcuts = read(.shortcuts, [] as [Maybe<Shortcut>]).compactMap(\.value)
        usesSystemShortcuts = read(.usesSystemShortcuts, standard.usesSystemShortcuts)
        clipboard = read(.clipboard, standard.clipboard)
    }

    /// Before there were looks, there was one keyboard, dark or light, with these choices. They stay on what were then Night and Day.
    private mutating func takeOver(from decoder: any Decoder) throws {
        enum Old: String, CodingKey { case light, material, appearance, accentKeys }
        let values = try decoder.container(keyedBy: Old.self)
        let light = try? values.decodeIfPresent(LightSettings.self, forKey: .light)
        var material = try? values.decodeIfPresent(Material.self, forKey: .material)
        // From before the keys were drawn anew there is no `accentKeys`. Solid was what everybody had: they get the new look.
        if !values.contains(.accentKeys), material == .solid { material = nil }
        let hasAccents = (try? values.decodeIfPresent(Bool.self, forKey: .accentKeys)) ?? false
        for var style in [Style.night, .day] {
            let original = style
            if let light { style.light = light }
            if let material { style.material = material }
            if hasAccents {
                // Amber space, coral return, and a teal key in the corner.
                style.keys = [
                    "space": KeyColors(cap: Tint(0xF3BB5C), legend: Tint(0x3A2A08)), "return": KeyColors(cap: Tint(0xE85C4A), legend: .white),
                    "layer": KeyColors(cap: Tint(0x17907A), legend: .white),
                ]
            }
            if style != original { styles.append(style) }
        }
        switch try? values.decodeIfPresent(String.self, forKey: .appearance) {
        case "light": look = Style.day.id
        case "dark": lightLook = Self.same
        default: break
        }
    }

    // MARK: Looks

    /// All there are: ours, as they were changed, and after them one's own.
    public var gallery: [Style] {
        Style.made.map { made in styles.first { $0.id == made.id } ?? made } + styles.filter { style in !Style.made.contains { $0.id == style.id } }
    }

    public func style(_ id: String) -> Style? { styles.first { $0.id == id } ?? Style.made.first { $0.id == id } }

    /// - Parameter dark: whether the phone, or the app, is dark.
    public func style(dark: Bool) -> Style {
        style(dark ? look : lookInLight) ?? .night
    }

    /// The look in light mode. Choosing the same is no choice: it follows the next look again.
    public var lookInLight: String {
        get { lightLook.flatMap { style($0)?.id } ?? look }
        set { lightLook = newValue == look ? nil : newValue }
    }

    /// A look for one opening of the keyboard, any but the last one.
    public func surprise(after last: String?) -> String? {
        isCircus ? gallery.map(\.id).filter { $0 != last }.randomElement() : nil
    }

    /// Keeps a changed look, or a new one. One that is as we made it needs no keeping.
    public mutating func keep(_ style: Style) {
        let place = styles.firstIndex { $0.id == style.id }
        if Style.made.contains(style) {
            if let place { styles.remove(at: place) }
        } else if let place {
            styles[place] = style
        } else {
            styles.append(style)
        }
    }

    /// Deletes one's own look, or takes back the changes to one of ours.
    public mutating func remove(_ id: String) {
        styles.removeAll { $0.id == id }
        if style(look) == nil { look = Style.night.id }
        if let lightLook, style(lightLook) == nil { self.lightLook = nil }
    }

    /// "My Taffy", and after it "My Taffy 2".
    public func newName(for style: Style) -> String {
        let taken = Set(gallery.map(\.name))
        let name = style.isOwn ? style.name : "My \(style.name)"
        if !taken.contains(name) { return name }
        // The number of the one it was copied from goes.
        let words = name.split(separator: " ")
        let base = words.count > 1 && words.last.flatMap { Int($0) } != nil ? words.dropLast().joined(separator: " ") : name
        return (2...).lazy.map { "\(base) \($0)" }.first { !taken.contains($0) } ?? base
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

    /// From here on the halves are learned apart from wide ones.
    var isCompact: Bool { compact >= 0.4 }

    public func isSplit(_ posture: Posture) -> Bool {
        switch split {
        case .never: false
        case .turned: posture == .openTurned
        case .open: posture == .open || posture == .openTurned
        }
    }
}
