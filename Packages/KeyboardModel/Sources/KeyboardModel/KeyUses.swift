import Foundation
import KeyboardCore

/// What a key of the letters' page does besides a tap. The app prints it small on the key, and lists it in full under the keyboard.
public struct KeyUses: Hashable, Sendable {
    /// What it gives when it is pulled down.
    public var number: String?
    /// All it offers when it is held, in this order: a hotkey comes first.
    public var held: [Held] = []
    /// What holding it does, where it offers nothing to choose from.
    public var hold: Hold?
    public var twice: Twice?
    /// The shortcuts that begin with it, the shortest first.
    public var shortcuts: [Shortcut] = []
    /// The held letters there is room for on the key itself: the Romanian ones, elsewhere the first two.
    public var accents: [String] = []

    public enum Hold: Sendable {
        case cursor, capitals, erases, repeats, keyboards

        public var title: String {
            switch self {
            case .cursor: "Moves the cursor"
            case .capitals: "Capitals while it is held"
            case .erases: "Goes on, then word by word"
            case .repeats: "Goes on"
            case .keyboards: "List of keyboards"
            }
        }
    }

    public enum Twice: Sendable {
        case period, capsLock
    }

    /// The hotkey among what it offers.
    public var hotkey: Held? { held.first { $0.letter == nil } }

    init(_ key: Key, _ settings: Settings) {
        switch key.action {
        case .character(let value):
            number = key.secondary
            held = key.held(isLetters: true, isCapital: false, hotkey: settings.hotkey(on: value))
            accents = Accents.printed(on: value)
        case .space: (hold, twice) = (.cursor, settings.doubleSpacePeriod ? .period : nil)
        case .shift: (hold, twice) = (.capitals, .capsLock)
        case .delete: hold = .erases
        case .nextKeyboard: hold = .keyboards
        case .tool: hold = KeyTool(key)?.repeats == true ? .repeats : nil
        default: break
        }
    }
}

extension Settings {
    /// What each key of the letters' page does, by its name in a look (`Theme.name(of:on:)`).
    public var keyUses: [String: KeyUses] {
        let request = KeyLayoutRequest(tools: showsTools ? tools : [], hasNumberRow: showsNumberRow, hasNumbersOnLetters: showsNumbersOnLetters)
        var uses: [String: KeyUses] = [:]
        for case .key(let key) in KeyLayouts.layout(request).rows.joined() { uses[Theme.name(of: key)] = KeyUses(key, self) }
        for shortcut in shortcuts.sorted(by: { ($0.typed.count, $0.id) < ($1.typed.count, $1.id) }) {
            uses[Self.key(for: shortcut, among: uses)]?.shortcuts.append(shortcut)
        }
        return uses
    }

    /// The key its first sign is on, or leads to.
    private static func key(for shortcut: Shortcut, among uses: [String: KeyUses]) -> String {
        guard let first = shortcut.typed.first else { return "layer" }
        let letter = String(first).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        if letter.count == 1, uses[letter] != nil { return letter }
        return first.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.properties.isVariationSelector } ? "emoji" : "layer"
    }

    func hotkey(on letter: String) -> Hotkey? { hotkeys[letter].flatMap { $0.isEmpty ? nil : $0 } }
}

extension Key {
    /// What it offers when it is held, as it will be typed.
    func held(isLetters: Bool, isCapital: Bool, hotkey: Hotkey?) -> [Held] {
        guard case .character(let value) = action else { return [] }
        var letters = alternates
        if isLetters, let number = secondary {
            // Behind the letter itself, so that a slow thumb types what it would have typed quickly.
            if letters.isEmpty { letters = [value] }
            letters.insert(number, at: (letters.firstIndex(of: value) ?? 0) + 1)
        }
        var held = letters.map { Held.letter(isCapital ? Accents.capital($0) : $0) }
        guard let hotkey else { return held }
        if held.isEmpty { held = [.letter(isCapital ? Accents.capital(value) : value)] }
        return [hotkey.held] + held
    }
}
