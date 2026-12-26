import KeyboardCore
import Testing

@testable import KeyboardModel

/// Two thumbs at once, slow presses and touches cut short: where letters were lost or came in the wrong order before.
struct OrderTests {
    private static func board(_ text: String = "", capitals: Bool = false) -> (Field, Board) {
        let field = Field(text)
        var settings = plain
        settings.capitalizes = capitals
        let board = Board(document: field, settings: settings)
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: capitals ? .sentences : .none, smartPunctuation: false))
        return (field, board)
    }

    @Test func returnComesBeforeTheLettersAfterIt() {
        let (field, board) = Self.board("hi")
        board.down(1, "return", at: 0)
        board.down(2, "o", at: 0.08)
        board.up(2, "o", at: 0.12)
        board.down(3, "k", at: 0.14)
        board.up(1, "return", at: 0.15)
        board.up(3, "k", at: 0.2)
        #expect(field.string == "hi\nok")
    }

    @Test(arguments: [false, true]) func theLastCapitalStaysWhenShiftLiftsFirst(capitals: Bool) {
        let (field, board) = Self.board(capitals: capitals)
        board.down(1, "shift", at: 0)
        for (step, letter) in ["u", "s", "a"].enumerated() {
            board.down(2 + step, letter, at: 0.3 + Double(step) * 0.12)
            if step < 2 { board.up(2 + step, letter, at: 0.38 + Double(step) * 0.12) }
        }
        board.up(1, "shift", at: 0.6)
        board.up(4, "a", at: 0.63)
        var time = 1.0
        board.type("b", at: &time)
        #expect(field.string == "USAb")
    }

    /// Where the sentence would begin with a capital, a tap on shift asks for a small letter, however fast it follows.
    @Test func aTapOnShiftTurnsACapitalOff() {
        let (field, board) = Self.board(capitals: true)
        board.down(1, "shift", at: 0)
        board.down(2, "i", at: 0.06)
        board.up(1, "shift", at: 0.08)
        board.up(2, "i", at: 0.12)
        #expect(field.string == "i")
    }

    /// Shift held for a while before the letter was meant for it, also where the sentence would begin with a capital anyway.
    @Test func shiftHeldBeforeOneLetterMakesItACapital() {
        for (delay, typed) in [(0.06, "i"), (0.15, "i"), (0.3, "I"), (0.9, "I")] {
            let (field, board) = Self.board(capitals: true)
            board.down(1, "shift", at: 0)
            board.down(2, "i", at: delay)
            board.up(1, "shift", at: delay + 0.03)
            board.up(2, "i", at: delay + 0.06)
            #expect(field.string == typed)
        }
    }

    @Test func turningCapsLockOffWhileLettersRollIn() {
        let (field, board) = Self.board()
        var time = 0.0
        board.tap("shift", at: &time)
        time = 0.2
        board.tap("shift", at: &time)
        #expect(board.engine.shift == .locked)
        board.type("a", at: &time)
        board.down(1, "shift", at: 3)
        board.down(2, "b", at: 3.05)
        board.down(3, "c", at: 3.1)
        board.up(1, "shift", at: 3.12)
        board.up(2, "b", at: 3.14)
        board.up(3, "c", at: 3.18)
        #expect(field.string == "Abc")
    }

    @Test(arguments: [[1, 3], [3, 1]]) func theLastCapitalStaysWhenBothTouchesAreCutShort(order: [Int]) {
        let (field, board) = Self.board()
        board.down(1, "shift", at: 0)
        board.down(2, "u", at: 0.3)
        board.up(2, "u", at: 0.4)
        board.down(3, "s", at: 0.5)
        for id in order { board.fingers.cancel(id) }
        #expect(field.string == "US")
        #expect(board.fingers.isIdle)
    }

    @Test func aLongHoldOnSpaceTypesNothingWhenThePhoneUnfolds() {
        for (held, typed) in [(0.5, "salut "), (3.0, "salut")] {
            let (field, board) = Self.board("salut")
            board.down(1, "space", at: 0)
            while let due = board.fingers.deadline, due <= held { board.fingers.tick(due) }
            board.layOut(places[1])
            #expect(field.string == typed)
        }
    }

    @Test func slidingFromNumbersToASignKeepsItWhenThePhoneUnfolds() {
        let (field, board) = Self.board()
        let numbers = board.frame("layer")
        board.fingers.land(1, x: numbers.midX, y: numbers.midY, at: 0)
        let five = board.grid.rows.joined().first { $0.key.text(shifted: false) == "5" }!.frame
        board.fingers.move(1, x: five.midX, y: five.midY, at: 0.2)
        board.layOut(places[1])
        board.fingers.lift(1, x: five.midX, y: five.midY, at: 0.3)
        #expect(field.string == "5")
        #expect(board.engine.layer == .letters)
    }

    @Test func slidingFromShiftTypesACapital() {
        for capitals in [false, true] {
            let (field, board) = Self.board(capitals: capitals)
            let d = board.frame("d")
            board.down(1, "shift", at: 0)
            board.fingers.move(1, x: d.midX, y: d.midY, at: 0.1)
            board.up(1, "d", at: 0.2)
            #expect(field.string == "D")
        }
    }

    /// Words with capitals by a held shift, with every order of lifting.
    @Test(arguments: [1, 2, 3] as [UInt64]) func capitalsByHoldingShift(seed: UInt64) {
        var random = SplitMix(seed)
        let capitals = seed % 2 == 0
        let (field, board) = Self.board(capitals: capitals)
        var expected = ""
        var time = 0.0
        for _ in 0..<1000 {
            let letters = (0..<Int.random(in: 1...4, using: &random)).map { _ in String("bfghjklmpqrvwx".randomElement(using: &random)!) }
            time += 0.5
            board.down(1, "shift", at: time)
            var before: String?
            for (step, letter) in letters.enumerated() {
                time += Double.random(in: 0.05...0.2, using: &random)
                board.down(2 + step, letter, at: time)
                if let before, Bool.random(using: &random) { board.up(1 + step, before, at: time + 0.01) }
                before = letter
                expected += letter.uppercased()
            }
            let last = 1 + letters.count
            if Bool.random(using: &random) { board.up(last, letters.last!, at: time + 0.03) }
            board.up(1, "shift", at: time + 0.05)
            board.up(last, letters.last!, at: time + 0.09)
            for id in 2..<last { board.up(id, letters[id - 2], at: time + 0.1) }
            time += 0.5
            board.type("n", at: &time)
            expected += "n"
        }
        #expect(field.string == expected)
        #expect(board.fingers.isIdle)
    }

    @Test func aRollingThumbCutShortStillTypes() {
        for away in [(12.0, 0.0), (-9, 9), (0, 14)] {
            let (field, board) = Self.board()
            let s = board.frame("s")
            board.down(1, "s", at: 0)
            board.fingers.move(1, x: s.midX + away.0, y: s.midY + away.1, at: 0.05)
            board.fingers.cancel(1)
            #expect(field.string == "s")
        }
    }

    @Test func aLetterWithItsAccentsOpenIsTypedWhenCutShort() {
        for leaves in [false, true] {
            let (field, board) = Self.board()
            board.down(1, "t", at: 0)
            board.fingers.tick(0.5)
            if leaves { board.leave() } else { board.fingers.cancel(1) }
            #expect(field.string == "ț")
        }
    }

    @Test func leavingWithARolledThumbTypesItsLetter() {
        for how in 0..<2 {
            let (field, board) = Self.board()
            let s = board.frame("s")
            board.down(1, "s", at: 0)
            board.fingers.move(1, x: s.midX + 12, y: s.midY, at: 0.05)
            if how == 0 { board.leave() } else { board.showsEmoji = true }
            #expect(field.string == "s")
        }
    }

    /// Going home starts on the bottom row and moves up.
    @Test func swipingUpFromTheBottomTypesNothing() {
        let (field, board) = Self.board()
        let space = board.frame("space")
        board.down(1, "space", at: 0)
        board.fingers.move(1, x: space.midX, y: space.midY - 14, at: 0.03)
        board.fingers.cancel(1)
        #expect(field.string.isEmpty)
    }

    /// A slow thumb types what it would have typed quickly, apart from the four letters whose hold means Romanian.
    @Test func aSlowPressTypesTheSame() {
        for (name, typed) in [("space", " "), ("e", "e"), ("o", "o"), ("n", "n"), ("g", "g"), ("c", "c"), ("a", "ă")] {
            let (field, board) = Self.board()
            board.down(1, name, at: 0)
            board.fingers.tick(0.5)
            board.up(1, name, at: 0.55)
            #expect(field.string == typed)
        }
        // The letter after a slow space comes after it.
        let (field, board) = Self.board("salut")
        board.down(1, "space", at: 0)
        board.fingers.tick(0.45)
        board.down(2, "l", at: 0.5)
        board.up(1, "space", at: 0.52)
        board.up(2, "l", at: 0.55)
        #expect(field.string == "salut l")
    }

    /// On every layer and in every kind of field.
    @Test func aHoldOffersThePlainKeyFirst() {
        for kind in [InputKind.text, .email, .url, .number, .decimal, .twitter, .webSearch] {
            for layer in [KeyboardLayer.letters, .numbers, .symbols] {
                for pad in [nil, Pad.digits, .decimal(mark: ",")] {
                    let layout = KeyLayouts.layout(KeyLayoutRequest(layer: layer, kind: kind, pad: pad, showsGlobe: true, isSplit: false))
                    for case .key(let key) in layout.rows.joined() where !key.alternates.isEmpty {
                        guard case .character(let value) = key.action else { continue }
                        #expect(key.alternates.contains(value))
                        #expect(key.alternates.first == value || ["ă", "î", "ș", "ț"].contains(key.alternates.first))
                        #expect(Set(key.alternates).count == key.alternates.count)
                    }
                }
            }
        }
    }

    @Test func holdingSpaceToMoveTheCursorTypesNoSpace() {
        let (field, board) = Self.board("salut")
        let space = board.frame("space")
        board.down(1, "space", at: 0)
        board.fingers.tick(0.45)
        board.fingers.move(1, x: space.midX - 20, y: space.midY, at: 0.5)
        board.fingers.move(1, x: space.midX, y: space.midY, at: 0.55)
        board.up(1, "space", at: 0.6)
        // Held for long without moving: the wish to move it was given up.
        board.down(1, "space", at: 1)
        board.fingers.tick(1.5)
        board.up(1, "space", at: 2.5)
        #expect(field.string == "salut")
        #expect(field.cursor == 5)
    }

    @Test func whatIsOfferedIsWhatIsTyped() {
        for name in ["a", "s", "e", "z", "i"] {
            for place in 0..<4 {
                let (field, board) = Self.board()
                var open: Choices?
                board.fingers.feedback = { if case .choices(let choices?) = $0 { open = choices } }
                var time = 0.0
                board.tap("shift", at: &time)
                let frame = board.frame(name)
                board.down(2, name, at: time)
                board.fingers.tick(time + 0.5)
                guard let first = open, first.options.indices.contains(place) else { continue }
                let to = frame.midX + first.frames[place].midX - first.frames[0].midX
                board.fingers.move(2, x: to, y: frame.midY, at: time + 0.6)
                board.fingers.lift(2, x: to, y: frame.midY, at: time + 0.7)
                #expect(field.string == first.options[place].letter)
                #expect(field.string.count == 1 && field.string == field.string.uppercased())
            }
        }
    }
}

extension Board {
    fileprivate func down(_ id: Int, _ name: String, at time: Double) {
        let frame = frame(name)
        fingers.land(id, x: frame.midX, y: frame.midY, at: time)
    }

    fileprivate func up(_ id: Int, _ name: String, at time: Double) {
        let frame = frame(name)
        fingers.lift(id, x: frame.midX, y: frame.midY, at: time)
    }
}
