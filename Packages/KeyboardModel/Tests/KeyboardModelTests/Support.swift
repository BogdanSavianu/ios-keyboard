import KeyboardCore

@testable import KeyboardModel

/// A text field that keeps its text and cursor, and can report late or cut, as apps do.
final class Field: TextDocument {
    private(set) var text: [Character] = []
    private(set) var cursor = 0

    init(_ text: String = "") {
        self.text = Array(text)
        cursor = self.text.count
    }

    var string: String { String(text) }
    var textBeforeInput: String? { String(text[..<cursor]) }
    var textAfterInput: String? { String(text[cursor...]) }

    func insert(_ value: String) {
        text.insert(contentsOf: value, at: cursor)
        cursor += value.count
    }

    func deleteBackward(_ count: Int) {
        let count = min(count, cursor)
        text.removeSubrange(cursor - count..<cursor)
        cursor -= count
    }

    func moveCursor(by offset: Int) { cursor = min(max(cursor + offset, 0), text.count) }
}

struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The Duo's four keyboard widths, as iOS gives them to a keyboard of ours.
let places = [
    Place(width: 452, isShort: false), Place(width: 528, isShort: true), Place(width: 669, isShort: false),
    Place(width: 801, isShort: false),
]

/// Types as written: no capitals, no smart quotes, no period for two spaces. Only the four usual rows.
var plain: Settings {
    var settings = Settings()
    settings.showsTools = false
    settings.showsNumbersOnLetters = false
    settings.capitalizes = false
    settings.doubleSpacePeriod = false
    settings.smartPunctuation = false
    return settings
}

extension Board {
    /// A keyboard in an empty field.
    static func plain(_ field: Field, _ place: Place = places[0], settings: Settings? = nil) -> Board {
        let board = Board(document: field, settings: settings ?? KeyboardModelTests.plain)
        board.layOut(place)
        board.sync(InputTraits(autocapitalization: settings == nil ? .none : .sentences, smartPunctuation: settings != nil))
        return board
    }

    func frame(_ name: String) -> Rect {
        for row in grid.rows {
            for item in row where Theme.name(of: item.key) == name { return item.frame }
        }
        fatalError("no key \(name)")
    }

    func tap(_ name: String, at time: inout Double) {
        let frame = frame(name)
        fingers.land(1, x: frame.midX, y: frame.midY, at: time)
        fingers.lift(1, x: frame.midX, y: frame.midY, at: time + 0.05)
        time += 0.4
    }

    /// Down and held, with the clock going on as the view does it.
    func hold(_ name: String, for seconds: Double, at time: inout Double) {
        let frame = frame(name)
        fingers.land(1, x: frame.midX, y: frame.midY, at: time)
        let end = time + seconds
        while time < end {
            time += 0.01
            fingers.tick(time)
        }
        fingers.lift(1, x: frame.midX, y: frame.midY, at: time)
        time += 0.4
    }

    func type(_ text: String, at time: inout Double) {
        for character in text { tap(character == " " ? "space" : String(character), at: &time) }
    }
}
