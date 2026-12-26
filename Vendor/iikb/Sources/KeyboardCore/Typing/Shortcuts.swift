/// Ours: a few signs that a longer text takes the place of, as "@@" for an address.
public struct Shortcut: Codable, Hashable, Sendable, Identifiable {
    public var typed: String
    public var text: String
    public var id: String { key }

    public static let typedLength = 20
    public static let textLength = 500

    public init(typed: String, text: String) {
        self.typed = typed
        self.text = text
    }

    /// As it is looked for: a capital makes no difference, nor the quote or dash that smart punctuation made of a plain one.
    var key: String { Self.key(typed) }
    static func key(_ typed: some StringProtocol) -> String {
        var key = ""
        for letter in typed {
            switch letter {
            case "’", "‘": key.append("'")
            case "“", "”", "„", "«", "»": key.append("\"")
            case "—": key.append("--")
            default: key.append(contentsOf: letter.lowercased())
            }
        }
        return key
    }

    public var isUsable: Bool { !typed.isEmpty && !typed.contains(where: \.isWhitespace) && !text.isEmpty && typed != text }

    /// Whether it is replaced with its last sign. The others wait for the end of the word: "vb" may go on as "vbulletin", and "@" as
    /// "@ana". So does one that another goes on from, or that one could never be typed. An emoji comes from a sheet of its own.
    public func isAtOnce(among all: [Shortcut]) -> Bool {
        endsWithSign && !all.contains { $0.key != key && $0.key.hasPrefix(key) }
    }

    fileprivate var endsWithSign: Bool {
        guard typed.count > 1, let last = typed.last else { return false }
        return !Words.isWordCharacter(last)
            && !last.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.properties.isVariationSelector }
    }
}

/// Ours: all shortcuts, to look for after each letter.
struct Shortcuts {
    private var all: [String: Shortcut] = [:]
    private var atOnce: Set<String> = []
    private var longest = 0

    init(_ all: [Shortcut] = []) {
        self.all = Dictionary(all.filter(\.isUsable).map { ($0.key, $0) }) { first, _ in first }
        // One prefix after the other, not each with each: there can be hundreds.
        var begun: Set<String> = []
        for key in self.all.keys { for length in 1..<max(key.count, 1) { begun.insert(String(key.prefix(length))) } }
        atOnce = Set(self.all.values.filter { $0.endsWithSign && !begun.contains($0.key) }.map(\.key))
        longest = self.all.keys.map(\.count).max() ?? 0
    }

    /// The longest one that this text ends with, from the start of a word, as it was typed and as it is written then.
    func ending(_ text: String, atOnce isAtOnce: Bool? = nil) -> Shortcut? {
        var found: Shortcut?
        var start = text.endIndex
        for _ in 0..<longest where start > text.startIndex {
            start = text.index(before: start)
            if text[start].isWhitespace { break }
            let key = Shortcut.key(text[start...])
            guard let shortcut = all[key], isAtOnce == nil || atOnce.contains(key) == isAtOnce, Self.canStart(after: text[..<start])
            else { continue }
            found = Shortcut(typed: String(text[start...]), text: Self.text(of: shortcut, typed: text[start...]))
        }
        return found
    }

    /// Whether one begins like this and goes on.
    func begin(with typed: String) -> Bool {
        let key = Shortcut.key(typed)
        return all.keys.contains { $0.hasPrefix(key) }
    }

    /// Not in the middle of a word: the "s" of "it's" is none.
    private static func canStart(after head: Substring) -> Bool {
        guard Words.startsWord(after: head.last) else { return false }
        guard let last = head.last, Words.apostrophes.contains(last) else { return true }
        return !(head.dropLast().last.map(Words.isWordCharacter) ?? false)
    }

    /// "Vb" at the start of a sentence gives a capital too. An address keeps its letters.
    private static func text(of shortcut: Shortcut, typed: Substring) -> String {
        let first = shortcut.text.prefix { !$0.isWhitespace }
        guard typed.first?.isUppercase == true, shortcut.typed.first?.isLowercase == true, first.first?.isLowercase == true,
            first.allSatisfy({ $0.isLetter || $0 == "-" || Words.apostrophes.contains($0) || TypingEngine.wordEnders.contains(String($0)) }),
            first.dropLast().allSatisfy({ $0 != "." && $0 != ":" })
        else { return shortcut.text }
        return shortcut.text.prefix(1).uppercased() + shortcut.text.dropFirst()
    }
}

/// Ours: shortcuts are replaced while typing and taken back with one tap on delete. What they write is `GivenText`.
extension TypingEngine {
    public mutating func use(_ shortcuts: [Shortcut]) { self.shortcuts = Shortcuts(shortcuts) }

    private var takesShortcuts: Bool { traits.takesShortcuts && panel == nil && text.selected.isEmpty }

    /// The one that a space would replace now. What was pasted or taken back is meant as it stands.
    var waitingShortcut: Shortcut? {
        guard takesShortcuts, let found = shortcuts.ending(text.before, atOnce: false), text.owned >= found.typed.count,
            !text.given.holds(found.typed.count)
        else { return nil }
        return found
    }

    /// Whether this sign ends a shortcut. Where addresses and names to sign in with are typed, a period goes on in one.
    func endsShortcut(_ sign: String) -> Bool {
        guard traits.allowsCorrection, traits.kind != .webSearch else { return false }
        return Self.wordEnders.contains(sign) || sign.count == 1 && Self.closers.contains(sign.first!) && !Words.apostrophes.contains(sign.first!)
    }

    /// Whether one ends with this emoji, which waits for a space like a word.
    func completesShortcut(_ emoji: String) -> Bool {
        takesShortcuts && !Words.current(in: text.before).isEmpty && shortcuts.ending(text.before + emoji) != nil
    }

    /// Replaces the one that this sign completes. The sign is written first, so that whatever brings it back brings back all of it.
    mutating func replaceShortcut(completedBy sign: String, in document: some TextDocument) -> Bool {
        guard takesShortcuts, let found = shortcuts.ending(text.before + sign, atOnce: true), case let written = found.typed.count - sign.count,
            text.owned >= written, !text.given.holds(written)
        else { return false }
        write(sign, in: document)
        replace(found, in: document)
        revert?.trailing = ""
        return true
    }

    /// Before what ends a word is written.
    mutating func replaceWaitingShortcut(in document: some TextDocument) {
        if let found = waitingShortcut { replace(found, in: document) }
    }

    /// From the suggestion bar.
    mutating func pickShortcut(_ long: String, in document: some TextDocument) -> Bool {
        guard let found = waitingShortcut, found.text == long else { return false }
        replace(found, in: document)
        spaceAfterPick(in: document)
        revert?.trailing = " "
        history.close()
        refreshShift()
        suggestionsChanged()
        return true
    }

    /// The one that waits was picked from the bar as it was typed.
    mutating func pickAsTyped(_ typed: String, in document: some TextDocument) -> Bool {
        guard let found = waitingShortcut, found.typed == typed else { return false }
        learnPending()
        keepShortcut()
        (typing, revert) = (WordTaps(), nil)
        spaceAfterPick(in: document)
        history.close()
        refreshShift()
        suggestionsChanged()
        return true
    }

    /// The one before the caret stays as it is.
    mutating func keepShortcut() {
        if let found = shortcuts.ending(text.before) { text.given.add(found.typed.count) }
    }

    /// The space after a word from the bar went behind the first sign ("salut; "), but that sign begins a shortcut (";;").
    mutating func beginShortcut(with sign: String, in document: some TextDocument) {
        guard takesShortcuts, text.owned >= 2, text.before.last == " ", let first = text.before.dropLast().last,
            shortcuts.begin(with: String(first) + sign)
        else { return }
        write(" " + String(first), replacing: 2, in: document)
    }

    private mutating func replace(_ shortcut: Shortcut, in document: some TextDocument) {
        learnPending()
        (lastSpace, stray) = (nil, nil)
        history.close()
        write(shortcut.text, replacing: shortcut.typed.count, in: document)
        text.given.add(shortcut.text.count, text: shortcut.text)
        replacement?.isShortcut = true
        history.close()
        typing = WordTaps()
        revert = Revert(original: shortcut.typed, replacement: shortcut.text, isShortcut: true)
    }

    mutating func takeBackShortcut(_ undo: Revert, in document: some TextDocument) {
        let trailing = undo.trailing ?? ""
        let length = undo.replacement.count + trailing.count
        guard text.owned >= length else { return write("", replacing: 1, in: document) }
        write(undo.original, replacing: length, in: document)
        text.given.add(undo.original.count)
        typing = WordTaps()
        if !trailing.isEmpty { write(trailing, in: document) }
        history.close()
    }
}
