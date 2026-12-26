import Foundation
import KeyboardCore
import KeyboardModel
import KeyboardWords

/// A text field for the bench.
final class Field: TextDocument {
    private(set) var text: [Character] = []

    var string: String { String(text) }
    var textBeforeInput: String? { string }
    var textAfterInput: String? { "" }

    func insert(_ value: String) { text += value }
    func deleteBackward(_ count: Int) { text.removeLast(min(count, text.count)) }
    func moveCursor(by offset: Int) {}
}

struct Random: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func gaussian() -> Double {
        let (u, v) = (Double.random(in: .ulpOfOne..<1, using: &self), Double.random(in: 0..<1, using: &self))
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}

/// Thumbs that land beside where they aim, as iikb simulates them: each tap off by a fifth of a key, m drifting toward n, b
/// toward the space bar, o toward i, and everything a bit low. In key pitches.
struct Thumbs {
    var noise = 0.2
    var drift: [Character: (x: Double, y: Double)] = ["m": (-0.4, 0.1), "b": (0, 0.55), "o": (-0.45, 0.1)]
    var others = (x: 0.0, y: 0.1)
    /// Somebody real, instead of all that.
    var person: Person?
    var random: Random

    /// How far off this tap is, in key pitches.
    mutating func miss(_ letter: Character) -> (x: Double, y: Double) {
        if let person { return person.misses[Int(random.next() % UInt64(person.misses.count))] }
        let drift = drift[letter] ?? others
        return (drift.x + random.gaussian() * noise, drift.y + random.gaussian() * noise)
    }
}

/// How one real person taps: how far each of their taps was from the middle of the key they meant, and how often it hit another.
/// What they leave out or tap twice is not in the recordings, so it is added in the proportion of a study of 37,000 people on their
/// own phones: 56 % wrong letters, 33 % missing, 11 % too many (Palin and others, 2019, userinterfaces.aalto.fi/typing37k).
struct Person {
    var misses: [(x: Double, y: Double)]
    var spaces: [(x: Double, y: Double)]
    var wrong: Double

    var missing: Double { wrong * 33 / 56 }
    var extra: Double { wrong * 11 / 56 }
}

/// Somebody typing on the keyboard itself: fingers on keys, layers, shift, holding for accents.
struct Typist {
    let board: Board
    let field = Field()
    var thumbs: Thumbs?
    /// Holds a key for ă, â, î, ș and ț. Otherwise types the plain letter.
    var holds: Bool
    var hits = Taps.Hits()
    private var time = 0.0
    private var letters: [Character: Rect] = [:]
    private var space = Rect(x: 0, y: 0, width: 0, height: 0)

    init(_ corrector: Corrector?, width: Double, thumbs: Thumbs? = nil, holds: Bool = false) {
        var settings = Settings()
        settings.smartPunctuation = false
        settings.split = .never
        // `ROWS=none` has only the four usual rows, `ROWS=numbers` a number row too.
        let rows = ProcessInfo.processInfo.environment["ROWS"]
        settings.showsTools = rows != "none"
        settings.showsNumbersOnLetters = rows != "none"
        settings.showsNumberRow = rows == "numbers"
        board = Board(document: field, settings: settings, corrector: corrector)
        self.thumbs = thumbs
        self.holds = holds
        board.layOut(Place(width: width, isShort: false))
        board.sync(traits)
        for (key, frame) in board.grid.rows.joined() {
            switch key.action {
            case .character(let letter): letters[Character(letter)] = frame
            case .space: space = frame
            default: break
            }
        }
    }

    /// `PAGE=40` types all after the first 40 sentences on a web page, where nothing is learned.
    private static let elsewhere = ProcessInfo.processInfo.environment["PAGE"].flatMap(Int.init) ?? .max
    private var sentences = 0
    private var traits: InputTraits {
        InputTraits(autocapitalization: .sentences, smartPunctuation: false, isPrivate: sentences > Self.elsewhere)
    }

    static let plain: [Character: Character] = ["ă": "a", "â": "a", "î": "i", "ș": "s", "ț": "t"]

    mutating func tap(x: Double, y: Double) {
        time += 0.4
        // Above the keys the touch is not theirs, as in KeyboardView. Recordings have a few taps far away.
        guard y > (board.showsTools ? -3 : -8) else { return }
        board.fingers.land(1, x: x, y: y, at: time)
        board.fingers.lift(1, x: x, y: y, at: time + 0.05)
    }

    private mutating func count(_ x: Double, _ y: Double, _ meant: String) {
        func label(_ at: (row: Int, key: Int)?) -> String? { at.flatMap { board.grid.rows[$0.row][$0.key].key.label } }
        hits.taps += 1
        if label(board.grid.index(atX: x, y: y)) == meant { hits.drawn += 1 }
        if label(board.key(atX: x, y: y)) == meant { hits.learned += 1 }
    }

    private mutating func press(where matches: (KeyAction) -> Bool) -> Bool {
        guard let frame = board.grid.rows.joined().first(where: { matches($0.key.action) })?.frame else { return false }
        tap(x: frame.midX, y: frame.midY)
        return true
    }

    mutating func type(_ character: Character) {
        if character == " " {
            guard var thumbs else { return tap(x: space.midX, y: space.midY) }
            if let person = thumbs.person {
                let at = person.spaces[Int(thumbs.random.next() % UInt64(person.spaces.count))]
                self.thumbs = thumbs
                return tap(person: at, isSpace: true)
            }
            let at = (
                x: space.midX + (thumbs.others.x + thumbs.random.gaussian() * thumbs.noise) * 45,
                y: space.midY + (thumbs.others.y + thumbs.random.gaussian() * thumbs.noise) * (space.height + board.metrics.rowGap)
            )
            self.thumbs = thumbs
            count(at.x, at.y, " ")
            return tap(x: at.x, y: at.y)
        }
        let lower = Character(character.lowercased())
        let base = Self.plain[lower] ?? lower
        guard let frame = letters[base] else { return other(character) }
        if board.engine.layer != .letters { _ = press { $0 == .layer(.letters) } }
        if board.engine.shift.isUppercase != (character != lower) { _ = press { $0 == .shift } }
        if holds, base != lower { return hold(frame, for: lower) }
        guard var thumbs else { return tap(x: frame.midX, y: frame.midY) }
        let pitch = (x: frame.width + board.metrics.keyGap, y: frame.height + board.metrics.rowGap)
        var off = thumbs.miss(base)
        defer { self.thumbs = thumbs }
        count(frame.midX + off.x * pitch.x, frame.midY + off.y * pitch.y, String(base))
        guard let person = thumbs.person else { return tap(x: frame.midX + off.x * pitch.x, y: frame.midY + off.y * pitch.y) }
        let chance = Double.random(in: 0..<1, using: &thumbs.random)
        if chance < person.missing { return }
        tap(x: frame.midX + off.x * pitch.x, y: frame.midY + off.y * pitch.y)
        guard chance > 1 - person.extra else { return }
        // One too many: the finger bounced, or brushed the key beside it.
        off = (off.x + thumbs.random.gaussian() * 0.1, off.y + thumbs.random.gaussian() * 0.1)
        if Bool.random(using: &thumbs.random) { off.x += Bool.random(using: &thumbs.random) ? 1 : -1 }
        tap(x: frame.midX + off.x * pitch.x, y: frame.midY + off.y * pitch.y)
    }

    /// A tap of somebody's own, in key pitches from the middle of q, or for a space from the middle of the space bar.
    mutating func tap(person at: (x: Double, y: Double), isSpace: Bool, meant: Character? = nil) {
        let (q, w, a) = (letters["q"]!, letters["w"]!, letters["a"]!)
        let row = a.midY - q.midY
        let place = isSpace
            ? (x: space.midX + at.x * space.width / 2, y: space.midY + at.y * row)
            : (x: q.midX + at.x * (w.midX - q.midX), y: q.midY + at.y * row)
        if let meant, meant == " " || letters[meant] != nil { count(place.x, place.y, String(meant)) }
        tap(x: place.x, y: place.y)
    }

    private mutating func hold(_ frame: Rect, for letter: Character) {
        var shown: Choices?
        board.fingers.feedback = { if case .choices(let choices?) = $0 { shown = choices } }
        board.fingers.land(1, x: frame.midX, y: frame.midY, at: time)
        board.fingers.tick(time + 0.45)
        if let shown, let at = shown.options.firstIndex(where: { $0.letter?.lowercased() == String(letter) }) {
            let x = frame.midX + shown.frames[at].midX - shown.frames[0].midX
            board.fingers.move(1, x: x, y: frame.midY, at: time + 0.5)
            board.fingers.lift(1, x: x, y: frame.midY, at: time + 0.6)
        }
        board.fingers.feedback = { _ in }
        time += 1
    }

    /// A sign or a digit, on whichever layer has it.
    private mutating func other(_ character: Character) {
        let action = KeyAction.character(String(character))
        for layer in [KeyboardLayer.numbers, .symbols] {
            if press(where: { $0 == action }) { return }
            _ = press { $0 == .layer(layer) }
        }
        _ = press { $0 == action }
    }

    /// One tap on delete.
    mutating func delete() { _ = press { $0 == .delete } }

    /// The next sentence, in a field with nothing in it, or with a sentence before.
    mutating func clear(after before: String = "") {
        // A stray tap opened the clipboard, and one person typed the next 97 sentences into it. Anybody would have closed it.
        board.open(nil)
        field.deleteBackward(.max)
        sentences += 1
        board.sync(traits)
        // Emptied first: a text the field had a moment ago reads as a late report of the app, and the next word stays as typed.
        guard !before.isEmpty else { return }
        field.insert(before)
        board.sync(traits)
    }
}
