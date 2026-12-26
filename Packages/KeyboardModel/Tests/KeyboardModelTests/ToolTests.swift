import Foundation
import Testing

@testable import KeyboardCore

@testable import KeyboardModel

/// The rows above the letters, the numbers on them, and what a held letter does.
struct ToolTests {
    static func board(_ text: String = "", _ change: (inout Settings) -> Void = { _ in }) -> (Field, Board) {
        var settings = plain
        settings.showsTools = true
        settings.showsNumbersOnLetters = true
        change(&settings)
        let field = Field(text)
        let board = Board.plain(field, settings: settings)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.use(mark: ".")
        return (field, board)
    }

    // MARK: The rows

    @Test func theLettersStayWhereTheyWere() {
        let (_, with) = Self.board { $0.showsNumberRow = true }
        let (_, without) = Self.board { ($0.showsTools, $0.showsNumbersOnLetters) = (false, false) }
        let lower = with.metrics.shortRowsHeight
        #expect(lower > 0 && with.metrics.keysHeight == without.metrics.keysHeight + lower)
        for name in ["q", "g", "m", "space", "return"] {
            #expect(with.frame(name).x == without.frame(name).x)
            #expect(with.frame(name).height == without.frame(name).height)
            #expect(abs(with.frame(name).y - without.frame(name).y - lower) < 0.001)
        }
    }

    @Test func whatIsShownIsWhatWasChosen() {
        let (_, board) = Self.board { ($0.tools, $0.showsNumberRow) = ([.close, .undo], true) }
        #expect(board.grid.rows.map(\.count) == [2, 10, 10, 9, 9, 5])
        #expect(board.grid.rows[0].map { KeyTool($0.key) } == [.close, .undo])
        // The numbers are not shown twice.
        #expect(board.grid.rows[2].allSatisfy { $0.key.secondary == nil })
        board.settings.tools = []
        #expect(board.grid.rows.count == 5)
        // There is no room on the folded phone turned.
        board.settings.tools = KeyTool.usual
        board.layOut(places[1])
        #expect(board.grid.rows.count == 5)
    }

    /// A tool is lower than a letter, and one hit by mistake costs more than one tapped twice.
    @Test func theLowerEdgeOfAToolBelongsToTheLetters() {
        let (_, board) = Self.board()
        let tool = board.grid.rows[0][0].frame
        #expect(board.key(atX: tool.midX, y: tool.midY)?.row == 0)
        #expect(board.key(atX: tool.midX, y: tool.y + tool.height - 1)?.row == 1)
        #expect(board.key(atX: tool.midX, y: 0)?.row == 0)
    }

    /// In the middle of a word, a tool is nearly always a letter that was missed.
    @Test func moreOfAToolBelongsToTheLettersWhileTyping() {
        let (_, board) = Self.board()
        let tool = board.grid.rows[0][0].frame
        let low = tool.y + tool.height * 0.8
        #expect(board.key(atX: tool.midX, y: low)?.row == 0)
        var time = 0.0
        board.tap("h", at: &time)
        #expect(board.key(atX: tool.midX, y: low)?.row == 1)
        #expect(board.key(atX: tool.midX, y: tool.midY)?.row == 0)
        board.fingers.tick(time + 2)
        #expect(board.key(atX: tool.midX, y: low)?.row == 0)
    }

    /// A slip is weighed against a tap anywhere among the letters, whatever stands above them.
    @Test func whatASlipCostsIsTheSameUnderAnyRows() {
        let (_, with) = Self.board { $0.showsNumberRow = true }
        let (_, without) = Self.board { ($0.showsTools, $0.showsNumbersOnLetters) = (false, false) }
        #expect(abs(with.grid.bounds.height - without.grid.bounds.height) < 0.001)
        #expect(abs(with.grid.bounds.width - without.grid.bounds.width) < 0.001)
    }

    /// Fast fingers overlap: what moves the cursor comes before a letter that landed after it.
    @Test func aToolStillHeldComesBeforeTheNextLetter() {
        let (field, board) = Self.board("ab") { $0.tools = [.left, .right, .undo, .redo] }
        let (left, x) = (board.grid.rows[0][0].frame, board.frame("x"))
        board.fingers.land(1, x: left.midX, y: left.midY, at: 0)
        board.fingers.land(2, x: x.midX, y: x.midY, at: 0.1)
        board.fingers.lift(2, x: x.midX, y: x.midY, at: 0.15)
        board.fingers.lift(1, x: left.midX, y: left.midY, at: 0.2)
        #expect(field.string == "axb")
    }

    @Test func theCursorAndTheHistoryHaveKeys() {
        let (field, board) = Self.board("ab") { $0.tools = [.left, .right, .undo, .redo] }
        var time = 0.0
        board.tap("left tool", at: &time)
        board.tap("x", at: &time)
        #expect(field.string == "axb")
        board.tap("undo tool", at: &time)
        #expect(field.string == "ab")
        board.tap("redo tool", at: &time)
        #expect(field.string == "axb")
        board.tap("right tool", at: &time)
        board.tap("y", at: &time)
        #expect(field.string == "axby")
    }

    @Test func aHeldArrowGoesOnAndTheOthersActOnce() {
        let (field, board) = Self.board(String(repeating: "a", count: 40)) { $0.tools = [.left, .close] }
        var closed = 0
        board.asks = { if $0 == .close { closed += 1 } }
        var time = 0.0
        board.hold("left tool", for: 1.5, at: &time)
        #expect((8...16).contains(40 - field.cursor))
        board.hold("close tool", for: 1.5, at: &time)
        #expect(closed == 1)
        #expect(field.string.count == 40)
    }

    /// A letter that is still down when a tool is tapped was typed before it.
    @Test func aLetterStillDownComesBeforeTheTool() {
        let (field, board) = Self.board { $0.tools = [.left] }
        let (a, left) = (board.frame("a"), board.frame("left tool"))
        board.fingers.land(1, x: a.midX, y: a.midY, at: 0)
        board.fingers.land(2, x: left.midX, y: left.midY, at: 0.05)
        board.fingers.lift(2, x: left.midX, y: left.midY, at: 0.1)
        board.fingers.lift(1, x: a.midX, y: a.midY, at: 0.15)
        #expect(field.string == "a" && field.cursor == 0)
    }

    /// Thumbs land high on the top letters. In a word that is still the letter, and after a digit it is a digit.
    @Test func aHighTapInAWordIsNotADigit() {
        for (before, wanted) in [("th", "the"), ("1", "13")] {
            let field = Field()
            let settings = Self.board { $0.showsNumberRow = true }.1.settings
            let board = Board(document: field, settings: settings, corrector: WordTests.lists.corrector())
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            var time = 0.0
            board.type(before, at: &time)
            let three = board.frame("3")
            board.fingers.land(1, x: three.midX, y: three.y + three.height - 4, at: time)
            board.fingers.lift(1, x: three.midX, y: three.y + three.height - 4, at: time + 0.05)
            #expect(field.string == wanted)
        }
    }

    // MARK: Numbers on the letters

    @Test func aLetterPulledDownIsItsNumber() {
        let (field, board) = Self.board()
        for (letter, number) in zip("qwertyuiop", "1234567890") {
            let frame = board.frame(String(letter))
            board.fingers.land(1, x: frame.midX, y: frame.midY, at: 0)
            for step in 1...6 { board.fingers.move(1, x: frame.midX + 2, y: frame.midY + Double(step) * 7, at: Double(step) * 0.01) }
            board.fingers.lift(1, x: frame.midX + 2, y: frame.midY + 42, at: 0.1)
            #expect(field.string.last == number)
        }
        #expect(field.string == "1234567890")
    }

    @Test func pulledBackUpItIsTheLetter() {
        let (field, board) = Self.board()
        let q = board.frame("q")
        board.fingers.land(1, x: q.midX, y: q.midY, at: 0)
        board.fingers.move(1, x: q.midX, y: q.midY + 40, at: 0.05)
        board.fingers.move(1, x: q.midX, y: q.midY + 2, at: 0.1)
        board.fingers.lift(1, x: q.midX, y: q.midY + 2, at: 0.12)
        #expect(field.string == "q")
    }

    /// Thumbs roll, mostly down and by a few points.
    @Test func aRollingThumbTypesTheLetter() {
        let (field, board) = Self.board()
        let e = board.frame("e")
        board.fingers.land(1, x: e.midX, y: e.midY - 10, at: 0)
        board.fingers.lift(1, x: e.midX + 6, y: e.midY + 8, at: 0.1)
        #expect(field.string == "e")
    }

    @Test func aHeldLetterOffersItsNumberBehindItself() {
        let (field, board) = Self.board()
        var shown: Choices?
        board.fingers.feedback = { if case .choices(let choices?) = $0 { shown = choices } }
        var time = 0.0
        board.hold("w", for: 0.6, at: &time)
        #expect(shown?.options == [.letter("w"), .letter("2")])
        #expect(field.string == "w")
        for letter in "qwertyuiop" {
            board.hold(String(letter), for: 0.6, at: &time)
            let letters = shown?.options.compactMap(\.letter) ?? []
            let own = letters.firstIndex(of: String(letter))
            #expect(own.map { letters[$0 + 1].first?.isNumber } == true, "\(letters)")
        }
    }

    // MARK: Hotkeys

    @Test func theFirstThingAHeldLetterOffersIsItsHotkey() {
        let (field, board) = Self.board { $0.hotkeys = ["e": .tool(.calculator), "k": .phrase("on my way"), "a": .phrase("")] }
        var shown: Choices?
        board.fingers.feedback = { if case .choices(let choices?) = $0 { shown = choices } }
        var time = 0.0
        board.hold("k", for: 0.6, at: &time)
        #expect(shown?.options == [.phrase("on my way"), .letter("k")])
        #expect(field.string == "on my way")
        board.hold("e", for: 0.6, at: &time)
        #expect(shown?.options.first == .tool(.calculator))
        #expect(shown?.options.dropFirst().first?.letter != nil)
        #expect(board.panel == .calculator && field.string == "on my way")
        board.open(nil)
        shown = nil
        // An empty one is none.
        board.hold("a", for: 0.6, at: &time)
        #expect(shown?.options.allSatisfy { $0.letter != nil } == true)
    }

    @Test func aHotkeyPassedOverIsALetter() {
        let (field, board) = Self.board { $0.hotkeys = ["w": .tool(.close)] }
        var closed = false
        board.asks = { _ in closed = true }
        var shown: Choices?
        board.fingers.feedback = { if case .choices(let choices?) = $0 { shown = choices } }
        let w = board.frame("w")
        board.fingers.land(1, x: w.midX, y: w.midY, at: 0)
        board.fingers.tick(0.5)
        let frames = shown!.frames
        board.fingers.lift(1, x: w.midX + frames[1].midX - frames[0].midX, y: w.midY, at: 0.6)
        #expect(field.string == "w" && !closed)
    }

    /// Somebody types on with another finger: the letter was meant, held a little long.
    @Test func typingOnNeverRunsAHotkey() {
        let (field, board) = Self.board { $0.hotkeys = ["w": .tool(.close), "o": .phrase("no")] }
        var closed = false
        board.asks = { _ in closed = true }
        let (w, o) = (board.frame("w"), board.frame("o"))
        board.fingers.land(1, x: w.midX, y: w.midY, at: 0)
        board.fingers.tick(0.5)
        board.fingers.land(2, x: o.midX, y: o.midY, at: 0.55)
        board.fingers.lift(1, x: w.midX, y: w.midY, at: 0.6)
        board.fingers.tick(1)
        board.fingers.cancel(2)
        #expect(field.string.hasPrefix("w") && !closed)
        #expect(!field.string.contains("n"))
    }

    // MARK: Panels

    @Test func theCalculatorKeepsItsKeysToItself() {
        let (field, board) = Self.board("Total: ")
        var time = 0.0
        board.tap("calculator tool", at: &time)
        #expect(board.panel == .calculator)
        for key in ["1", "2", "×", "4", "delete", "3", "="] { board.tap(key, at: &time) }
        #expect(field.string == "Total: ")
        #expect(board.calculator.result == "36")
        board.write(board.calculator.result!)
        #expect(field.string == "Total: 36" && board.panel == nil)
        board.tap("a", at: &time)
        #expect(field.string == "Total: 36a")
    }

    /// No key moves under a finger: the rows above stay, and the letters come back to where they were.
    @Test(arguments: [ToolPanel.calculator, .clipboard]) func aPanelTakesTheLettersPlaceOnly(_ panel: ToolPanel) {
        let (_, board) = Self.board { $0.showsNumberRow = true }
        let (tools, height, signature) = (board.grid.rows[0].map(\.frame), board.metrics.keysHeight, board.grid.signature)
        board.open(panel)
        #expect(board.grid.rows[0].map(\.frame) == tools)
        #expect(board.metrics.keysHeight == height)
        #expect(board.grid.signature == "")
        board.open(nil)
        #expect(board.grid.signature == signature)
    }

    /// Another field must not get what was meant for the calculator, nor the other way round.
    @Test func anotherFieldClosesThePanel() {
        let (_, board) = Self.board()
        board.open(.calculator)
        board.sync(InputTraits(kind: .email, autocapitalization: .none, smartPunctuation: false))
        #expect(board.panel == nil)
    }

    @Test func aTextIsWrittenAsItIs() {
        for text in ["dont", "două  spații", "https://example.org/a?b=1", "rând\nnou"] {
            let field = Field("a ")
            let board = Board(document: field, settings: Settings(), corrector: WordTests.lists.corrector())
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .sentences, smartPunctuation: true))
            board.write(text)
            var time = 0.0
            #expect(field.string == "a " + text)
            board.tap("space", at: &time)
            #expect(field.string == "a " + text + " ")
        }
    }

    /// Held down long enough, delete takes whole words. Never those in the app.
    @Test func deleteHeldInTheCalculatorLeavesTheAppAlone() {
        let (field, board) = Self.board("do not touch this")
        board.open(.calculator)
        var time = 0.0
        for _ in 0..<12 { board.tap("7", at: &time) }
        let delete = board.frame("delete")
        board.fingers.land(1, x: delete.midX, y: delete.midY, at: time)
        for step in 1...80 { board.fingers.tick(time + Double(step) * 0.1) }
        board.fingers.lift(1, x: delete.midX, y: delete.midY, at: time + 8.1)
        #expect(board.calculator.written.isEmpty)
        #expect(field.string == "do not touch this")
    }

    /// Pasting is no reason to change the word before it.
    @Test func aPasteLeavesTheWordBeforeItAlone() {
        let field = Field()
        let board = Board(document: field, settings: Settings(), corrector: WordTests.lists.corrector())
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: true))
        var time = 0.0
        board.type("teh", at: &time)
        board.write("@example.org")
        #expect(field.string == "teh@example.org")
        // Once a pasted word is deleted, the next one is typed.
        for _ in 0..<field.string.count { board.deleteBackward() }
        board.write("dont")
        for _ in 0..<4 { board.deleteBackward() }
        board.type("teh ", at: &time)
        #expect(field.string == "the ")
    }

    @Test func theWordAfterAPastedOneIsCorrected() {
        for text in ["dont", "dont "] {
            let field = Field()
            let board = Board(document: field, settings: Settings(), corrector: WordTests.lists.corrector())
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: true))
            board.write(text)
            var time = 0.0
            if text.last != " " { board.tap("space", at: &time) }
            board.type("teh ", at: &time)
            #expect(field.string == "dont the ")
        }
    }

    // MARK: Settings

    @Test func toolsOfAnotherVersionAreLeftOut() throws {
        let saved = #"{"tools":["undo","laser","undo","close"],"hotkeys":{"k":{"phrase":{"_0":"hi"}},"l":{"laser":{}}}}"#
        let settings = try JSONDecoder().decode(Settings.self, from: Data(saved.utf8))
        #expect(settings.tools == [.undo, .close])
        #expect(settings.hotkeys == ["k": .phrase("hi")])
        let again = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        #expect(again == settings)
    }
}

struct CalculatorTests {
    private func press(_ keys: String, mark: Character = ".") -> Calculator {
        var calculator = Calculator(mark: mark)
        for key in keys {
            switch key {
            case "<": calculator.delete()
            case "p": calculator.press("( )")
            default: calculator.press(String(key))
            }
        }
        return calculator
    }

    @Test(arguments: [
        ("184÷3×2", "184÷3×2", "122.666667"), ("2+3×4", "2+3×4", "14"), ("0.1+0.2", "0.1+0.2", "0.3"), ("7+", "7+", nil),
        ("50%", "50%", "0.5"), ("p2+3p×4", "(2+3)×4", "20"), ("2p3", "2×(3", "6"), ("2p3+4", "2×(3+4", "14"),
        ("−5+2", "−5+2", "-3"), ("007", "7", nil), (".5×4", "0.5×4", "2"), ("1..5+1", "1.5+1", "2.5"),
        ("8+×2", "8×2", "16"), ("×÷4", "4", nil), ("9−<+1", "9+1", "10"), ("12<3+1", "13+1", "14"), ("5÷0", "5÷0", nil), ("1÷3", "1÷3", "0.333333"), ("−2÷3", "−2÷3", "-0.666667"),
        ("1÷30000", "1÷30000", "0.0000333333333333"), ("99999999×99999999", "99999999×99999999", "9.9999998e+15"),
    ]) func itCalculates(_ keys: String, _ written: String, _ result: String?) {
        let calculator = press(keys)
        #expect(calculator.written == written)
        #expect(calculator.result == result, "\(keys)")
    }

    @Test func itGoesOnFromWhatItMade() {
        #expect(press("2+3=").written == "5")
        #expect(press("2+3=×4").result == "20")
        #expect(press("2+3=7").written == "7")
        #expect(press("2+3=<").written == "")
        #expect(press("2,5×2", mark: ",").result == "5")
        #expect(press("5÷2", mark: ",").result == "2,5")
    }

    /// Whatever is pressed, it never holds something that can't be read.
    @Test func anyKeysInAnyOrder() {
        let keys = Array("0123456789.+−×÷%p<=")
        var random = SplitMix(4)
        for _ in 0..<3000 {
            var calculator = Calculator()
            for _ in 0..<random.next() % 24 {
                let key = keys.randomElement(using: &random)!
                if key == "<" { calculator.delete() } else { calculator.press(key == "p" ? "( )" : String(key)) }
                #expect(calculator.written.count <= Calculator.length + 2)
            }
            #expect(!zip(calculator.written, calculator.written.dropFirst()).contains { "+×÷".contains($0) && "+×÷%".contains($1) })
        }
    }
}

struct ClipboardTests {
    private var on: ClipboardChoice {
        var choice = ClipboardChoice()
        choice.isOn = true
        return choice
    }

    @Test func nothingIsKeptUntilItIsSwitchedOn() {
        var clipboard = Clipboard()
        #expect(!Settings().clipboard.isOn)
        let kept = clipboard.keep("hello", choice: Settings().clipboard, at: 0)
        #expect(!kept)
        #expect(clipboard.items.isEmpty)
    }

    @Test func itForgetsWhenItsTimeIsOver() {
        var clipboard = Clipboard()
        clipboard.keep("old", choice: on, at: 0)
        clipboard.keep("pinned", choice: on, at: 1)
        clipboard.setPinned(true, clipboard.items[0])
        clipboard.keep("new", choice: on, at: 80_000)
        clipboard.expire(on, at: 86_401)
        #expect(Set(clipboard.items.map(\.content.preview)) == ["pinned", "new"])
        clipboard.removeUnpinned()
        #expect(clipboard.items.map(\.content.preview) == ["pinned"])
    }

    @Test(arguments: ["482913", "123-456", "482 913", "hunter2!Q", "Tr0ub4dor", "parola1234", "aB3$kLm9!x", "4111 1111 1111 1111"]) func codesAndPasswordsAreLeftOut(_ text: String) {
        var clipboard = Clipboard()
        let kept = clipboard.keep(text, choice: on, at: 0)
        #expect(!kept)
    }

    @Test(arguments: [
        "hello", "Ne vedem la 7", "0721 234 567", "+40721234567", "0721234567", "https://example.org/a?b=C1", "Str. Lungă 12", "RO49", "RO49AAAA1B31007593840000", "wow!!!",
    ]) func ordinaryTextIsKept(_ text: String) {
        var clipboard = Clipboard()
        let kept = clipboard.keep(text, choice: on, at: 0)
        #expect(kept)
    }

    @Test func aDeletedTextIsNotWrittenInTheListOfWhatToDelete() {
        var clipboard = Clipboard()
        clipboard.keep("one", choice: on, at: 1)
        clipboard.keep("two", choice: on, at: 2)
        let part = Clipboard.part(clipboard.items.first { $0.content.preview == "one" }!)
        #expect(!part.contains("one"))
        clipboard.forget(part)
        #expect(clipboard.items.map(\.content.preview) == ["two"])
    }

    @Test func itStaysSmall() {
        var clipboard = Clipboard()
        for i in 0..<300 { clipboard.keep("text number \(i)", choice: on, at: Double(i)) }
        #expect(clipboard.items.count == Clipboard.capacity)
        for i in 0..<100 { clipboard.keep(String(repeating: "b ", count: 2000) + "\(i)", choice: on, at: Double(300 + i)) }
        #expect(clipboard.items.reduce(0) { $0 + $1.content.preview!.count } <= Clipboard.allLength)
        #expect(clipboard.items.first?.content.preview?.hasSuffix("99") == true)
        for text in [String(repeating: "a ", count: 20_000), " \n"] {
            let kept = clipboard.keep(text, choice: on, at: 400)
            #expect(!kept)
        }
    }
}
