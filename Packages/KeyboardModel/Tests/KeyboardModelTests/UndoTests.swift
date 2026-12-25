import Foundation
import KeyboardWords
import Testing

@testable import KeyboardCore
@testable import KeyboardModel

/// The button above the keys: it takes the last correction back, also after more was typed.
struct UndoTests {
    static let lists = WordLists()
    static let sentence = SentenceModel(
        url: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../build/model/sentence.model"))

    private func board(_ field: Field, reads: Bool = false) -> Board {
        let corrector = Self.lists.corrector()
        if reads { corrector.sentence = Self.sentence }
        let board = Board(document: field, settings: plain, corrector: corrector)
        board.ranksElsewhere = true
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return board
    }

    /// The signs are on another layer.
    private func write(_ text: String, on board: Board, at time: inout Double) {
        for character in text {
            guard ",.".contains(character) else { board.type(String(character), at: &time); continue }
            for key in ["layer", String(character), "layer"] { board.tap(key, at: &time) }
        }
    }

    @Test(arguments: ["teh ", "teh dog ", "teh dog is he", "teh dog, is he", "teh dog is here. "])
    func itPutsBackWhatWasTyped(text: String) {
        let field = Field()
        let board = board(field)
        var time = 0.0
        #expect(board.undoable == nil)
        write(text, on: board, at: &time)
        #expect(field.string == "the" + text.dropFirst(3))
        #expect(board.undoable == "teh")
        board.undoCorrection(to: board.undoable ?? "")
        #expect(field.string == text)
        #expect(board.undoable == nil)
        // The word in progress goes on, and "teh" was meant.
        board.type("r teh ", at: &time)
        #expect(field.string.hasSuffix("r teh "), "\(field.string)")
    }

    @Test func nothingIsLeftToUndo() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        // Out of reach.
        board.type("teh dog is here and we are all going to see it now ", at: &time)
        #expect(field.string.hasPrefix("the dog"))
        #expect(board.undoable == nil)
        // Deleted.
        board.type("teh ", at: &time)
        #expect(board.undoable == "teh")
        for _ in 0..<5 { board.tap("delete", at: &time) }
        #expect(board.undoable == nil)
        // Taken back with delete.
        board.type(" adn ", at: &time)
        #expect(board.undoable == "adn")
        board.tap("delete", at: &time)
        #expect(field.string.hasSuffix(" adn "))
        #expect(board.undoable == nil)
        // The cursor went elsewhere.
        board.type("wiht ", at: &time)
        #expect(board.undoable == "wiht")
        field.moveCursor(by: -3)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        let before = field.string
        #expect(board.undoable == nil)
        board.undoCorrection(to: board.undoable ?? "")
        #expect(field.string == before)
    }

    /// However many corrections there were, of whatever kind, taking all of them back leaves the letters as they were tapped.
    @Test(arguments: [1, 2, 3, 4, 5, 6] as [UInt64]) func allOfItComesBack(seed: UInt64) {
        var random = SplitMix(seed)
        let words = """
            the and with that from this have about because people would their there which should
            nu stie ca sa fac asa vreau maine casa esti si in ce mai bine poate trebuie acum intr dar cand
            """.split(whereSeparator: \.isWhitespace).map(String.init)
        var corrected = 0
        for reads in [false, true] {
            var field = Field()
            var board = board(field, reads: reads)
            var time = 0.0
            for round in 0..<40 {
                if round % 10 == 0 { (field, time) = (Field(), 0); board = self.board(field, reads: reads) }
                let start = field.string.count
                var text = ""
                while text.count < 28 {
                    var word = Array(words.randomElement(using: &random)!)
                    if word.count > 3, Int.random(in: 0..<2, using: &random) == 0 {
                        let at = Int.random(in: 1..<word.count - 1, using: &random)
                        switch Int.random(in: 0..<3, using: &random) {
                        case 0: word.swapAt(at, at + 1)
                        case 1: word.remove(at: at)
                        default: word[at] = "bghjkn".randomElement(using: &random)!
                        }
                    }
                    text += String(word) + [" ", " ", " ", ", ", ". "].randomElement(using: &random)!
                }
                // Also in the middle of a word.
                text += ["", "ma", "th"].randomElement(using: &random)!
                write(text, on: board, at: &time)
                var undone = 0
                var steps = [field.string]
                while board.undoable != nil, undone < 20 {
                    let (before, wanted) = (field.string, board.undoable!)
                    board.undoCorrection(to: board.undoable ?? "")
                    #expect(field.string != before && field.string.contains(wanted))
                    undone += 1
                    steps.append(field.string)
                }
                corrected += undone
                #expect(String(field.string.dropFirst(start)) == text, "\(steps)")
                // The word that was in progress is finished now, and may be corrected too.
                board.type(" ", at: &time)
                while board.undoable != nil { board.undoCorrection(to: board.undoable ?? "") }
            }
        }
        #expect(corrected > 60, "\(corrected)")
    }

    /// "as" became "aș" when "vrea" followed, and that was wrong.
    @Test func aWordThatWasReadAgainComesBackToo() {
        let field = Field()
        let board = board(field, reads: true)
        var time = 0.0
        board.type("as vrea sa merg ", at: &time)
        #expect(field.string == "aș vrea să merg ")
        #expect(board.undoable == "sa")
        board.undoCorrection(to: board.undoable ?? "")
        #expect(field.string == "aș vrea sa merg ")
        board.undoCorrection(to: board.undoable ?? "")
        #expect(field.string == "as vrea sa merg ")
        #expect(board.undoable == nil)
        #expect(board.takeLog().tally.undone == 2)
    }

    /// "the" went on to be "then", which nobody corrected.
    @Test func aWordThatGoesOnIsAnotherWord() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("teh d", at: &time)
        #expect(board.undoable == "teh")
        for _ in 0..<2 { board.tap("delete", at: &time) }
        #expect(field.string == "the")
        board.type("n ", at: &time)
        #expect(field.string == "then ")
        #expect(board.undoable == nil)
    }

    /// The other thumb is still on the space bar, which ends a word that is corrected too.
    @Test func itUndoesWhatItShowed() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("teh adn", at: &time)
        let shown = board.undoable
        #expect(shown == "teh")
        let space = board.frame("space")
        board.fingers.land(7, x: space.midX, y: space.midY, at: time)
        board.undoCorrection(to: shown!, at: time + 0.1)
        board.fingers.lift(7, x: space.midX, y: space.midY, at: time + 0.2)
        #expect(field.string == "teh and ")
        // Nothing happens for a word that is not the last one any more.
        board.undoCorrection(to: "teh")
        #expect(field.string == "teh and ")
    }

    /// In a chat what stands before a return was sent.
    @Test func itStopsAtAReturn() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("teh ", at: &time)
        board.tap("return", at: &time)
        board.type("ok", at: &time)
        #expect(board.undoable == nil)
    }

    /// A field that takes no more letters refuses what is too long, and must not end up empty.
    @Test func aFullFieldKeepsItsText() {
        let field = Full(limit: 10)
        let corrector = Self.lists.corrector()
        let board = Board(document: field, settings: plain, corrector: corrector)
        board.ranksElsewhere = true
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        var time = 0.0
        board.type("thhe dog is", at: &time)
        #expect(field.text == "the dog is")
        board.undoCorrection(to: board.undoable ?? "")
        #expect(field.text == "thhe dog i")
    }

    /// After a period "dog" begins a sentence, and "teh" is not the word before it.
    @Test func noPairAcrossAPeriod() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        write("teh. dog is ", on: board, at: &time)
        #expect(field.string == "the. dog is ")
        board.undoCorrection(to: "teh")
        #expect(field.string == "teh. dog is ")
        #expect(board.engine.history.words(after: 0).first { $0.text == "dog" }?.previous != "teh")
    }
}

/// A field with room for so many letters. What is too long is refused as a whole, as `shouldChangeCharactersIn` does.
private final class Full: TextDocument {
    private(set) var text = ""
    private let limit: Int
    init(limit: Int) { self.limit = limit }
    var textBeforeInput: String? { text }
    var textAfterInput: String? { "" }
    func insert(_ value: String) { if text.count + value.count <= limit { text += value } }
    func deleteBackward(_ count: Int) { text.removeLast(min(count, text.count)) }
    func moveCursor(by offset: Int) {}
}
