import KeyboardCore
import Testing

@testable import KeyboardModel

struct TouchTests {
    /// Ten thousand touches anywhere on the keys, gaps and edges included, up to three fingers at once, at about eleven a
    /// second, rolling up to 12 points, with the phone folded and turned while fingers are down. Every letter, sign, space
    /// and return must be typed once, as the key it landed on, in the order the fingers landed.
    @Test(arguments: [1, 2, 3, 4] as [UInt64]) func noTapIsLost(seed: UInt64) {
        var random = SplitMix(seed)
        let field = Field()
        let board = Board.plain(field)
        var expected = ""
        var time = 0.0
        var down: [(id: Int, x: Double, y: Double, up: Double)] = []
        var pressed = 0
        var folds = 0
        board.fingers.feedback = { if case .pressed = $0 { pressed += 1 } }
        var touches = 0
        while touches < 10_000 {
            time += Double.random(in: 0.02...0.16, using: &random)
            for finger in down where finger.up <= time { board.fingers.lift(finger.id, x: finger.x, y: finger.y, at: finger.up) }
            down.removeAll { $0.up <= time }
            if touches % 97 == 96 {
                board.layOut(places.randomElement(using: &random)!)
                folds += 1
                // iOS takes back the touches that were down.
                if Bool.random(using: &random) {
                    for finger in down.shuffled(using: &random) { board.fingers.cancel(finger.id) }
                    down = []
                }
            }
            if down.count >= 3 { continue }
            let x = Double.random(in: -2...board.grid.width + 2, using: &random)
            let y = Double.random(in: -3...board.metrics.keysHeight + 3, using: &random)
            let spot = board.grid.index(atX: x, y: y)!
            let key = board.grid.rows[spot.row][spot.key].key
            let isReturn = key.action == .return
            guard let text = isReturn ? "\n" : key.action == .space ? " " : key.text(shifted: false) else { continue }
            // Return acts on lifting, and folding takes it back, so that a message isn't sent by it.
            if isReturn, touches % 97 > 90 { continue }
            touches += 1
            expected += text
            board.fingers.land(touches, x: x, y: y, at: time)
            // A finger drifts a little while it is down. Further up from the bottom row it is on its way home, and types nothing when
            // the phone folds.
            let highest = spot.row == 3 ? -8.0 : -12
            let (dx, dy) = (Double.random(in: -12...12, using: &random), Double.random(in: highest...12, using: &random))
            board.fingers.move(touches, x: x + dx, y: y + dy, at: time + 0.01)
            down.append((touches, x + dx, y + dy, time + Double.random(in: 0.03...0.2, using: &random)))
        }
        for finger in down { board.fingers.lift(finger.id, x: finger.x, y: finger.y, at: time + 1) }
        #expect(field.string == expected)
        #expect(pressed == 10_000)
        #expect(folds > 90)
        #expect(board.fingers.isIdle)
    }

    @Test func overlappingFingersTypeInTheOrderTheyLanded() {
        let field = Field()
        let board = Board.plain(field)
        let (t, h, e) = (board.frame("t"), board.frame("h"), board.frame("e"))
        board.fingers.land(1, x: t.midX, y: t.midY, at: 0)
        board.fingers.land(2, x: h.midX, y: h.midY, at: 0.03)
        board.fingers.land(3, x: e.midX, y: e.midY, at: 0.06)
        board.fingers.lift(2, x: h.midX, y: h.midY, at: 0.08)
        board.fingers.lift(3, x: e.midX, y: e.midY, at: 0.09)
        board.fingers.lift(1, x: t.midX, y: t.midY, at: 0.1)
        #expect(field.string == "the")
    }

    @Test(arguments: [("a", "ă"), ("i", "î"), ("s", "ș"), ("t", "ț")])
    func holdingTypesTheRomanianLetter(key: String, letter: String) {
        for place in places {
            let field = Field()
            let board = Board.plain(field, place)
            let frame = board.frame(key)
            board.fingers.land(1, x: frame.midX + 6, y: frame.midY, at: 0)
            #expect(board.fingers.deadline != nil)
            board.fingers.tick(0.4)
            board.fingers.move(1, x: frame.midX + 9, y: frame.midY - 3, at: 0.45)
            board.fingers.lift(1, x: frame.midX + 9, y: frame.midY - 3, at: 0.5)
            #expect(field.string == letter)
            #expect(letter.unicodeScalars.allSatisfy { ![0x15F, 0x163, 0x15E, 0x162].contains($0.value) }, "a cedilla")
        }
    }

    @Test func slidingWhileHeldPicksTheNextLetter() {
        let field = Field()
        let board = Board.plain(field)
        let frame = board.frame("a")
        var shown: Choices?
        board.fingers.feedback = { if case .choices(let choices) = $0, let choices { shown = choices } }
        board.fingers.land(1, x: frame.midX, y: frame.midY, at: 0)
        board.fingers.tick(0.4)
        let step = shown!.frames[1].midX - shown!.frames[0].midX
        board.fingers.move(1, x: frame.midX + step, y: frame.midY, at: 0.5)
        board.fingers.lift(1, x: frame.midX + step, y: frame.midY, at: 0.6)
        #expect(field.string == "â")
        #expect(shown!.frames.allSatisfy { $0.x >= 0 && $0.x + $0.width <= board.grid.width + 0.01 })
    }

    /// Nothing can be drawn above the keyboard. Without a bar there, what the top row offers is beside the key, not under the thumb.
    @Test func theTopRowsLettersAreNotUnderTheThumb() {
        for place in places {
            for room in [0.0, 44] {
                let board = Board.plain(Field(), place)
                board.fingers.roomAbove = room
                var shown: Choices?
                board.fingers.feedback = { if case .choices(let choices?) = $0 { shown = choices } }
                for name in ["t", "i", "e", "a", "s"] {
                    let frame = board.frame(name)
                    board.fingers.land(1, x: frame.midX, y: frame.midY, at: 0)
                    board.fingers.tick(0.4)
                    let first = shown!.frames[0]
                    let isAbove = first.y + first.height <= frame.y
                    let isBeside = first.x >= frame.x + frame.width || first.x + first.width <= frame.x
                    #expect(isAbove || isBeside, "\(name) at \(place.width) with \(room)")
                    #expect(shown!.frames.allSatisfy { $0.y >= -room && $0.x >= 0 && $0.x + $0.width <= board.grid.width + 0.01 })
                    board.fingers.cancelAll()
                }
            }
        }
    }

    @Test func slidingPastAKeyTypesTheOneItEndsOn() {
        let field = Field()
        let board = Board.plain(field)
        let (r, u) = (board.frame("r"), board.frame("u"))
        board.fingers.land(1, x: r.midX, y: r.midY, at: 0)
        board.fingers.move(1, x: u.midX, y: u.midY, at: 0.1)
        board.fingers.lift(1, x: u.midX, y: u.midY, at: 0.15)
        #expect(field.string == "u")
    }

    @Test func aSwipeTheSystemTakesTypesNothingAndAStillTapDoes() {
        let field = Field()
        let board = Board.plain(field)
        let space = board.frame("space")
        board.fingers.land(1, x: space.midX, y: space.midY, at: 0)
        board.fingers.move(1, x: space.midX, y: space.midY - 40, at: 0.05)
        board.fingers.cancel(1)
        #expect(field.string.isEmpty)
        let g = board.frame("g")
        board.fingers.land(2, x: g.midX, y: g.midY, at: 1)
        board.fingers.cancel(2)
        #expect(field.string == "g")
    }

    @Test func deleteRepeatsAndThenTakesWords() {
        let field = Field(String(repeating: "word ", count: 20))
        let board = Board.plain(field)
        let delete = board.frame("delete")
        board.fingers.land(1, x: delete.midX, y: delete.midY, at: 0)
        #expect(field.text.count == 99)
        var time = 0.0
        var steps = 0
        while let due = board.fingers.deadline, steps < 20 {
            time = due
            board.fingers.tick(time)
            steps += 1
        }
        board.fingers.lift(1, x: delete.midX, y: delete.midY, at: time)
        #expect(board.fingers.deadline == nil)
        // One at once, sixteen letters, then four words.
        #expect(field.text.count < 99 - 16 - 3 * 4)
        #expect(time < 3)
    }

    @Test func holdingSpaceMovesTheCursor() {
        let field = Field("salut lume")
        let board = Board.plain(field)
        let space = board.frame("space")
        board.fingers.land(1, x: space.midX, y: space.midY, at: 0)
        board.fingers.tick(0.4)
        board.fingers.move(1, x: space.midX - 45, y: space.midY, at: 0.5)
        board.fingers.move(1, x: space.midX - 36, y: space.midY, at: 0.6)
        board.fingers.lift(1, x: space.midX - 36, y: space.midY, at: 0.7)
        #expect(field.string == "salut lume")
        #expect(field.cursor == 6)
    }

    @Test func shiftWorksTappedHeldAndLocked() {
        let field = Field()
        let board = Board.plain(field)
        var time = 0.0
        board.tap("shift", at: &time)
        board.type("ab", at: &time)
        // Held while another finger types.
        let shift = board.frame("shift")
        board.fingers.land(9, x: shift.midX, y: shift.midY, at: time)
        time += 0.1
        board.type("cd", at: &time)
        board.fingers.lift(9, x: shift.midX, y: shift.midY, at: time)
        time += 1
        board.type("e", at: &time)
        // Two quick taps lock it.
        for offset in [0.0, 0.15] {
            board.fingers.land(8, x: shift.midX, y: shift.midY, at: time + offset)
            board.fingers.lift(8, x: shift.midX, y: shift.midY, at: time + offset + 0.05)
        }
        time += 1
        board.type("fg", at: &time)
        board.tap("shift", at: &time)
        board.type("h", at: &time)
        #expect(field.string == "AbCDeFGh")
    }

    @Test func slidingFromTheNumberKeyTypesOneSignAndComesBack() {
        let field = Field()
        let board = Board.plain(field)
        let numbers = board.frame("layer")
        board.fingers.land(1, x: numbers.midX, y: numbers.midY, at: 0)
        #expect(board.engine.layer == .numbers)
        let five = board.frame("5")
        board.fingers.move(1, x: five.midX, y: five.midY, at: 0.1)
        board.fingers.lift(1, x: five.midX, y: five.midY, at: 0.2)
        #expect(field.string == "5")
        #expect(board.engine.layer == .letters)
        var time = 1.0
        board.tap("layer", at: &time)
        #expect(board.engine.layer == .numbers)
        board.type("12", at: &time)
        #expect(field.string == "512")
    }

    @Test func capitalsAndTwoSpacesFollowTheSettings() {
        let field = Field()
        let board = Board.plain(field, settings: Settings())
        var time = 0.0
        board.type("Q".lowercased() + "u", at: &time)
        board.type("  ", at: &time)
        board.type("a", at: &time)
        #expect(field.string == "Qu. A")
    }

    @Test func aTapInAKeysMiddleIsThatKey() {
        for place in places {
            let board = Board.plain(Field(), place)
            for (r, row) in board.grid.rows.enumerated() {
                for (k, item) in row.enumerated() {
                    for (dx, dy) in [(0, 0), (0.24, 0.24), (-0.24, 0.24), (0.24, -0.24)] {
                        let spot = board.key(
                            atX: item.frame.midX + dx * item.frame.width, y: item.frame.midY + dy * item.frame.height)
                        #expect(spot! == (r, k))
                    }
                }
            }
        }
    }

    /// Every key at random, with other fingers down, folds, touches taken back and the emoji opened and closed: each of
    /// these changes the keys in the middle of a touch. It only has to come through, with no finger left behind once the
    /// last one lifted.
    @Test(arguments: [1, 2, 3, 4, 5, 6] as [UInt64]) func anyKeyAtAnyMoment(seed: UInt64) {
        var random = SplitMix(seed)
        let field = Field()
        let board = Board.plain(field, settings: Settings())
        var opened = 0
        var down: [Int: (x: Double, y: Double)] = [:]
        for step in 0..<20_000 {
            let time = Double(step) * 0.07
            board.fingers.tick(time)
            if board.fingers.grid.signature != board.grid.signature { Issue.record("fingers on other keys, step \(step)") }
            switch Int.random(in: 0..<100, using: &random) {
            case 0..<45:
                let at = (
                    x: Double.random(in: 0...board.grid.width, using: &random),
                    y: Double.random(in: 0...board.metrics.keysHeight, using: &random))
                down[step] = at
                board.fingers.land(step, x: at.x, y: at.y, at: time)
            case 45..<90:
                guard let (id, at) = down.sorted(by: { $0.key < $1.key }).randomElement(using: &random) else { continue }
                board.fingers.lift(id, x: at.x + Double.random(in: -30...30, using: &random), y: at.y, at: time)
                down[id] = nil
            case 90..<94:
                guard let id = down.keys.sorted().randomElement(using: &random) else { continue }
                board.fingers.cancel(id)
                down[id] = nil
            case 94..<96: board.layOut(places.randomElement(using: &random)!)
            case 96..<98: board.sync(InputTraits(kind: [.text, .email, .number].randomElement(using: &random)!))
            default:
                if board.showsEmoji {
                    opened += 1
                    board.type(emoji: "👍🏽", base: "👍")
                    board.showsEmoji = false
                }
            }
        }
        for (id, at) in down { board.fingers.lift(id, x: at.x, y: at.y, at: 20_000 * 0.07) }
        #expect(board.fingers.isIdle && board.fingers.deadline == nil)
        #expect(!board.fingers.holdsShift)
        #expect(opened > 20)
        board.leave()
        #expect(board.fingers.isIdle)
    }
}
