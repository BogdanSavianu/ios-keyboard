import KeyboardWords
import Testing

@testable import KeyboardCore
@testable import KeyboardModel

/// A digit inside a word is most likely a letter that was missed.
struct DigitTests {
    private func board(_ field: Field, isRow: Bool) -> Board {
        var settings = plain
        (settings.showsNumberRow, settings.showsNumbersOnLetters) = (isRow, !isRow)
        let board = Board(document: field, settings: settings, corrector: WordTests.lists.corrector())
        board.ranksElsewhere = true
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return board
    }

    private func type(_ text: String, on board: Board, isRow: Bool, at time: inout Double) {
        let row = Array("qwertyuiop")
        for character in text {
            guard !isRow, let place = Array("1234567890").firstIndex(of: character) else { board.type(String(character), at: &time); continue }
            // A top letter that was pulled down.
            let key = board.frame(String(row[place]))
            board.fingers.land(1, x: key.midX, y: key.midY, at: time)
            board.fingers.move(1, x: key.midX, y: key.midY + key.height * 0.8, at: time + 0.03)
            board.fingers.lift(1, x: key.midX, y: key.midY + key.height * 0.8, at: time + 0.06)
            time += 0.4
        }
    }

    private func typed(_ text: String, isRow: Bool = true) -> String {
        let field = Field()
        var time = 0.0
        type(text, on: board(field, isRow: isRow), isRow: isRow, at: &time)
        return field.string
    }

    @Test(arguments: [
        ("cont8nue ", "continue "), ("contin8e ", "continue "), ("please cont8nue ", "please continue "), ("th8s ", "this "), ("w9rk ", "work "),
        ("tomo4row ", "tomorrow "), ("n8mber ", "number "), ("toda6y ", "today "), ("sch8mbat ", "schimbat "), ("int4ebare ", "întrebare "),
        ("mul5umesc ", "mulțumesc "), ("trebu8e ", "trebuie "), ("s9unt ", "sunt "), ("aft3rnopn ", "afternoon "),
    ], [true, false])
    func aDigitInAWordIsALetter(_ pair: (text: String, wanted: String), _ isRow: Bool) { #expect(typed(pair.text, isRow: isRow) == pair.wanted) }

    @Test(arguments: [
        "2026", "8", "1500", "b2b", "h2o", "mp3", "covid19", "l8ter", "sk8er", "gr8t", "gr8", "web3js", "log4j", "word2vec", "s24", "x86asm", "f1lm", "user4name",
        "room2b", "win7pro", "c3po", "abc4def", "utf8mb", "p2pool", "B2Bs", "SW4RT", "iPad4mini", "qwe3rty", "m4a", "i18n", "k8s", "part2of",
        "ap1a", "ap2a", "ap9a", "et3c", "a4le", "bl4a", "gpt4o",
    ])
    func codesAndNumbersStay(_ text: String) {
        let field = Field()
        var time = 0.0
        let board = board(field, isRow: true)
        field.insert(String(text.dropLast()))
        // Pasted but for its last character: with capitals, and with no taps.
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.type(text.suffix(1).lowercased() + " ", at: &time)
        #expect(field.string.lowercased() == text.lowercased() + " ")
        if text == text.lowercased() { #expect(typed(text + " ") == text + " ") }
    }

    /// In the gap under a digit a tap means the letter below it, also where no known word goes on that way ("poziti" is "poziți"). In the middle
    /// of the digit it is the digit.
    @Test(arguments: [("poziti", "3", "e"), ("cont", "8", "i"), ("est", "3", "e"), ("proprietat", "8", "i")])
    func aLowTapOnADigitIsTheLetterBelow(_ word: String, _ digit: String, _ letter: String) {
        for (isLow, wanted) in [(true, letter), (false, digit)] {
            let field = Field()
            var time = 0.0
            let board = board(field, isRow: true)
            board.type(word, at: &time)
            let key = board.frame(digit)
            board.fingers.land(1, x: key.midX, y: isLow ? key.y + key.height : key.midY, at: time)
            board.fingers.lift(1, x: key.midX, y: isLow ? key.y + key.height : key.midY, at: time + 0.05)
            #expect(field.string == word + wanted)
        }
    }

    @Test func deleteBringsTheDigitBack() {
        let field = Field()
        var time = 0.0
        let board = board(field, isRow: true)
        board.type("cont8nue ", at: &time)
        #expect(field.string == "continue ")
        board.tap("delete", at: &time)
        #expect(field.string == "cont8nue ")
        board.type("it ", at: &time)
        #expect(field.string == "cont8nue it ")
    }

    /// The digit was far from its letter: that says nothing of where the letter is tapped.
    @Test func aDigitTeachesNoBorder() throws {
        let field = Field()
        var time = 0.0
        let board = board(field, isRow: true)
        for _ in 0..<10 { board.type("cont8nue ", at: &time) }
        let learned = try #require(board.engine.corrector).memory.touches.recent.values
        #expect(learned.contains { $0["c"]?.isEmpty == false } && learned.allSatisfy { ($0["i"] ?? []).isEmpty })
    }

    /// Space after a comma, hit a little high: "heart,!Kimberly".
    @Test(arguments: [",", "?", ".", "!"], ["!", "?", ","]) func aSpaceAfterASignMayLandHigh(_ sign: String, _ above: String) {
        func after(deleting: Bool = false, _ share: Double) -> String {
            let field = Field(), board = board(field, isRow: false)
            var time = 0.0
            func tap(_ x: Double, _ y: Double) {
                board.fingers.land(1, x: x, y: y, at: time)
                board.fingers.lift(1, x: x, y: y, at: time + 0.05)
                time += 0.4
            }
            func press(_ action: KeyAction) {
                guard let frame = board.grid.rows.joined().first(where: { $0.key.action == action })?.frame else { return }
                tap(frame.midX, frame.midY)
            }
            for letter in "heart" { board.type(String(letter), at: &time) }
            press(.layer(.numbers))
            press(.character(sign))
            if deleting {
                press(.character(sign))
                press(.delete)
            }
            let key = board.frame(above)
            tap(key.midX, key.y + key.height * share)
            return field.string
        }
        #expect(after(0.97) == "heart" + sign + (above == sign ? above : " "))
        // From its middle the key is the key, and so it is for whoever is changing signs.
        #expect(after(0.7) == "heart" + sign + above)
        #expect(after(deleting: true, 0.97) == "heart" + sign + above)
    }

    /// An "m" that lands a little too far right is on delete's edge, and took the space before it away.
    @Test func theEdgeOfDeleteIsTheLetterBesideIt() {
        func after(_ text: String, share: Double = 0.03) -> String {
            let field = Field(), board = board(field, isRow: false)
            var time = 0.0
            for character in text { board.type(String(character), at: &time) }
            let key = board.frame("delete")
            func tap(_ share: Double) {
                board.fingers.land(1, x: key.x + key.width * share, y: key.midY, at: time)
                board.fingers.lift(1, x: key.x + key.width * share, y: key.midY, at: time + 0.05)
                time += 0.4
            }
            tap(share)
            return field.string
        }
        #expect(after("so") == "som")
        #expect(after("of ", share: 0.3) == "of")
        // Nothing begins so.
        #expect(after("xq") == "x")
        // A correction is taken back.
        #expect(after("teh ") == "teh ")
    }

    @Test func aFingerThatLeavesDeleteTypesTheLetter() {
        let field = Field(), board = board(field, isRow: false)
        var time = 0.0
        for character in "so" { board.type(String(character), at: &time) }
        let key = board.frame("delete"), m = board.frame("m")
        board.fingers.land(1, x: key.x + key.width * 0.03, y: key.midY, at: time)
        board.fingers.move(1, x: m.midX, y: m.midY, at: time + 0.2)
        for _ in 0..<3 { board.fingers.deadline.map { board.fingers.tick($0) } }
        board.fingers.lift(1, x: m.midX, y: m.midY, at: time + 1)
        #expect(field.string == "som")
    }

    @Test func deleteHeldOnItsEdgeDeletes() {
        let field = Field(), board = board(field, isRow: false)
        var time = 0.0
        for character in "maybe so" { board.type(String(character), at: &time) }
        let key = board.frame("delete")
        board.fingers.land(1, x: key.x + key.width * 0.03, y: key.midY, at: time)
        #expect(field.string == "maybe so")
        for _ in 0..<3 {
            time = board.fingers.deadline ?? .nan
            board.fingers.tick(time)
        }
        board.fingers.lift(1, x: key.x + key.width * 0.03, y: key.midY, at: time + 0.01)
        #expect(field.string == "maybe")
        #expect(board.fingers.isIdle)
    }
}
