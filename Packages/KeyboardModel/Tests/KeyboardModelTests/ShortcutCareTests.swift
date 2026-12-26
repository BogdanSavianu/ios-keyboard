import Foundation
@testable import KeyboardCore
import Testing

@testable import KeyboardModel

/// A field of one app, which empties it when a message is sent, and takes only so much.
private final class Message: TextDocument {
    var text: [Character] = []
    var limit = Int.max
    var string: String { String(text) }
    var textBeforeInput: String? { string }
    var textAfterInput: String? { "" }
    func insert(_ value: String) { if text.count + value.count <= limit { text += Array(value) } }
    func deleteBackward(_ count: Int) { text.removeLast(min(count, text.count)) }
    func moveCursor(by offset: Int) {}
}

/// What a shortcut must never do: lose a sign, reach into a word, or teach the keyboard an address.
extension ShortcutTests {
    private static let private_ = [
        Shortcut(typed: "@@", text: "ana.pop@example.com"), Shortcut(typed: "$$", text: "Maria Popescuxyz"), Shortcut(typed: "ib", text: "Popescuxyz"),
        Shortcut(typed: "vb", text: "vorbim mai târziu"), Shortcut(typed: "zz", text: "strada lunga"), Shortcut(typed: "##", text: "spune vb"),
    ]

    private func memory(_ board: Board) throws -> TypingMemory { try #require(board.engine.corrector).memory }

    // MARK: Nothing of it is learned

    @Test(arguments: ["$$", "@@", "ib ", "scrie la @@"])
    func notWhenTheMessageIsSent(keys: String) throws {
        let field = Message()
        let board = board(field) { $0.shortcuts = Self.private_ }
        var time = 0.0
        type(keys, on: board, at: &time)
        field.text = []
        board.sync(board.engine.traits)
        let words = try memory(board).counts.keys.filter { $0 != "la" && $0 != "scrie" }
        #expect(words.isEmpty)
        // The same for what is pasted, and when the keyboard goes away.
        board.write("Maria Popescuxyz")
        board.engine.endSession()
        let later = try memory(board).counts.keys.filter { $0 != "la" && $0 != "scrie" }
        #expect(later.isEmpty)
    }

    @Test(arguments: ["ib pa ", "$$ pa bine ", "ib teh ", "ib pa, ", "$$ xpa< ", "ib << pa "])
    func notWithTheWordsAfterIt(keys: String) throws {
        let field = Field()
        let board = board(field) { ($0.shortcuts, $0.keepsLog) = (Self.private_, true) }
        var time = 0.0
        type(keys, on: board, at: &time)
        let memory = try memory(board)
        #expect(!"\(memory.counts) \(String(describing: memory.following)) \(String(describing: memory.fixes))".lowercased().contains("popescu"))
        #expect(!"\(board.takeLog())".lowercased().contains("popescu"))
        // What is typed itself is learned as always.
        if keys.contains("pa ") { #expect(memory.counts["pa"] != nil) }
    }

    /// By then it looks like any other text of the field.
    @Test func notWhenSomebodyGoesBackIntoIt() throws {
        let field = Field()
        let board = board(field) { ($0.shortcuts, $0.keepsLog, $0.suggests) = (Self.private_, true, true) }
        var time = 0.0
        type("ib ca", on: board, at: &time)
        // As a tap into the first word does.
        field.moveCursor(by: -5)
        board.sync(board.engine.traits)
        #expect(field.textBeforeInput == "Popescux" && board.engine.suggestions.isEmpty)
        type("a ", on: board, at: &time)
        field.moveCursor(by: 5)
        board.sync(board.engine.traits)
        #expect(field.string == "Popescuxa yz ca")
        let memory = try memory(board)
        #expect(!"\(memory.counts) \(String(describing: memory.fixes)) \(board.takeLog())".lowercased().contains("popescu"))
    }

    @Test func notAfterUndoAndRedo() throws {
        let field = Field()
        let board = board(field) { $0.shortcuts = Self.private_ }
        var time = 0.0
        type("$$", on: board, at: &time)
        board.perform(.undo)
        #expect(field.string == "$$", "every sign that was typed is back")
        board.perform(.redo)
        type(" pa ", on: board, at: &time)
        #expect(field.string == "Maria Popescuxyz pa ")
        let memory = try memory(board)
        #expect(!"\(memory.counts) \(String(describing: memory.following))".lowercased().contains("popescu"))
    }

    // MARK: What it wrote stays as it is

    @Test func itIsNotCorrectedLater() {
        for keys in ["zz x<< ", "zz x<<.", "zz.<< ", "zz< x<< "] {
            let text = typed(keys) { $0.shortcuts = Self.private_ }
            #expect(!text.contains("ă"), "\(keys): \(text)")
        }
    }

    @Test func itIsNotReplacedAgain() {
        #expect(typed("## ") { $0.shortcuts = Self.private_ } == "spune vb ")
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.write("ne auzim vb")
        type(" vb ", on: board, at: &time)
        #expect(field.string == "ne auzim vb vorbim mai târziu ", "pasted, then typed")
    }

    /// A text can end in a space, and the next word is typed like any other.
    @Test func theNextWordIsCorrectedAsAlways() {
        let greeting = [Shortcut(typed: "!!", text: "Salut, ")]
        #expect(typed("!!nustiu ") { $0.shortcuts = greeting } == "Salut, " + typed("nustiu ") { $0.shortcuts = [] })
    }

    // MARK: No sign is lost

    /// A field that is nearly full takes the deleting and refuses the longer text.
    @Test(arguments: [("scrie la @@", 20), ("scrie la vb ", 20), ("@@", 10), ("vb ", 10)])
    func aFieldThatRefusesItKeepsWhatWasTyped(keys: String, limit: Int) {
        let (field, clock) = (Message(), Hand())
        field.limit = limit
        let board = board(field, clock: clock)
        var time = 0.0
        for key in keys {
            type(String(key), on: board, at: &time)
            clock.time += 0.15
        }
        clock.time += 0.3
        board.checkApp()
        #expect(field.string == keys)
        board.sync(board.engine.traits)
        #expect(board.engine.text.before == keys)
    }

    /// An app that empties the field did not refuse anything: a message was sent.
    @Test(arguments: ["@@ da", "salut @@", "vb\n"])
    func nothingComesBackIntoAFieldThatWasSent(keys: String) {
        let (field, clock) = (Message(), Hand())
        let board = board(field, clock: clock)
        var time = 0.0
        type(keys, on: board, at: &time)
        field.text = []
        board.sync(board.engine.traits)
        clock.time += 0.4
        board.checkApp()
        #expect(field.string.isEmpty)
    }

    // MARK: Where it is replaced

    @Test func notInsideWordsAndAddresses() {
        let short = [Shortcut(typed: "s", text: "sunt"), Shortcut(typed: "m", text: "mulțumesc"), Shortcut(typed: "n", text: "nu"), Shortcut(typed: "vb", text: "vorbim")]
        for keys in ["it's ", "i'm ", "n-am ", "m-am ", "s-a "] {
            #expect(typed(keys) { $0.shortcuts = short } == typed(keys) { $0.shortcuts = [] })
        }
        #expect(typed("'s ") { $0.shortcuts = short } == "'sunt ", "after a quote that opens")
        let search = InputTraits(kind: .webSearch, autocapitalization: .none, isPrivate: true)
        let name = InputTraits(content: .username, autocapitalization: .none, autocorrection: false, isPrivate: true)
        for traits in [search, name] {
            #expect(typed("vb.", traits: traits) == "vb.")
            #expect(typed("vb ", traits: traits) == "vorbim mai târziu ")
        }
    }

    @Test func whateverEndsAWordEndsIt() {
        #expect(typed("(vb)") == "(vorbim mai târziu)")
        #expect(typed("(vb)<") == "(vb)")
        let field = Field()
        let board = board(field)
        var time = 0.0
        type("vb", on: board, at: &time)
        board.type(emoji: "👍", base: nil)
        #expect(field.string == "vorbim mai târziu👍")
    }

    /// The first ";" goes in front of the space that a word from the bar brought.
    @Test func afterAWordFromTheBar() throws {
        let field = Field()
        let board = board(field) { ($0.suggests, $0.shortcuts) = (true, [Shortcut(typed: ";;", text: "LONG")]) }
        var time = 0.0
        type("salu", on: board, at: &time)
        board.accept(try #require(board.suggestions.last { $0.kind != .literal }))
        let picked = field.string
        type(";", on: board, at: &time)
        #expect(field.string == picked.dropLast() + "; ")
        type(";", on: board, at: &time)
        #expect(field.string == picked + "LONG")
        type("<", on: board, at: &time)
        #expect(field.string == picked + ";;")
    }

    // MARK: Taken back

    @Test func itWorksAgainInTheNextMessage() {
        let field = Message()
        let board = board(field) { $0.suggests = true }
        var time = 0.0
        type("vb <<", on: board, at: &time)
        #expect(field.string == "vb" && !board.suggestions.contains { $0.kind == .shortcut }, "the bar offers only what the space does")
        type(" ", on: board, at: &time)
        #expect(field.string == "vb ")
        field.text = []
        board.sync(board.engine.traits)
        type("vb ", on: board, at: &time)
        #expect(field.string == "vorbim mai târziu ")
    }

    @Test func theSignItselfFromTheBarTeachesNothing() throws {
        let field = Field()
        let board = board(field) { ($0.suggests, $0.shortcuts) = (true, [Shortcut(typed: "@", text: "MAIL")]) }
        var time = 0.0
        type("@", on: board, at: &time)
        board.accept(board.suggestions[0])
        #expect(field.string == "@ ")
        let memory = try memory(board)
        #expect(memory.kept.isEmpty && memory.counts.isEmpty)
    }

    // MARK: How it is written

    @Test func aCapitalGivesACapital() {
        #expect(typed("Vb ") == "Vorbim mai târziu ")
        let others = [Shortcut(typed: "mail", text: "ana.pop@example.com"), Shortcut(typed: "Ok", text: "bine"), Shortcut(typed: "nr", text: "0712 345 678")]
        #expect(typed("Mail Ok Nr ") { $0.shortcuts = others } == "ana.pop@example.com bine 0712 345 678 ")
    }

    /// Smart punctuation makes one dash of two, and curls quotes.
    @Test(arguments: ["--", "x--", "q\"", "-->", "''"])
    func signsThatSmartPunctuationChanges(keys: String) {
        for saved in [keys, keys.replacingOccurrences(of: "--", with: "—").replacingOccurrences(of: "\"", with: "”").replacingOccurrences(of: "'", with: "’")] {
            let text = typed(keys + " ") { ($0.smartPunctuation, $0.shortcuts) = (true, [Shortcut(typed: saved, text: "LONG")]) }
            #expect(text == "LONG ", "\(saved)")
        }
    }

    @Test func anEmojiAtTheEndWaits() {
        let hug = Shortcut(typed: "xo❤️", text: "hugs")
        #expect(!hug.isAtOnce(among: []) && Shortcut(typed: "@@", text: "a").isAtOnce(among: [hug]))
        #expect(!Shortcut(typed: ";;", text: "a").isAtOnce(among: [Shortcut(typed: ";;x", text: "b")]))
        let field = Field()
        let board = board(field) { $0.shortcuts = [hug] }
        var time = 0.0
        type("xo", on: board, at: &time)
        board.type(emoji: "❤️", base: nil)
        type(" ", on: board, at: &time)
        #expect(field.string == "hugs ")
    }

    // MARK: Its place in the text

    /// Counted from the caret, through all that can happen around it.
    @Test func thePlacesFollowTheText() {
        var text = TextState()
        func given() -> String {
            let whole = Array(text.before + text.selected + (text.after ?? ""))
            let caret = text.before.count
            return String(whole.indices.map { text.given.holds(1, endingBack: caret - $0 - 1) ? whole[$0] : "_" })
        }
        text.reconcile(before: "a ", after: "")
        text.insert("name@x.ro")
        text.given.add(9, text: "name@x.ro")
        text.insert(" bc")
        #expect(given() == "__name@x.ro___")
        text.moveCursor(by: -8)
        #expect(text.before == "a name" && given() == "__name@x.ro___")
        text.insert("ZZ")
        #expect(given() == "__name__@x.ro___")
        text.deleteBackward(4)
        #expect(text.before == "a na" && given() == "__na@x.ro___")
        // The app says something else: it is found again only where all of it stands.
        text.reconcile(before: "so name@x", after: ".ro and name@x.ro!")
        #expect(given() == "___name@x.ro_____name@x.ro_")
        text.reconcile(before: "so na", after: ".ro and name@x.ro!", selected: "me@x")
        #expect(given() == "___name@x.ro_____name@x.ro_")
        text.insert("Q")
        #expect(text.before == "so naQ" && given() == "___na_.ro_____name@x.ro_")
        text.reconcile(before: "", after: "")
        text.reconcile(before: "name@x.ro", after: "")
        #expect(given() == "_________", "another message, typed by hand")
    }

    // MARK: Whatever is pressed

    /// What we think is in the field is what is there, and one delete brings back exactly what was typed.
    @Test func ourTextIsTheTextOfTheField() {
        let shortcuts = Self.private_ + [Shortcut(typed: "adr", text: "Strada\nLungă 5\n"), Shortcut(typed: "fam", text: "👨‍👩‍👧 e\u{301} 🇷🇴"), Shortcut(typed: "a@", text: "x"), Shortcut(typed: ";;", text: "b")]
        let keys = ["@", "@@", "vb", " ", " ", "<", "<", "<", "s", ";", "!", "zz", "fam", "adr", ".", "-", "'", "\n", "x", "ș", ")", "$$", "##"]
        for seed in 0..<150 as Range<UInt64> {
            var random = SplitMix(seed)
            let (field, clock) = (Field(["", "abc", "ana are "][Int(seed % 3)]), Hand())
            let board = board(field, clock: clock) {
                ($0.shortcuts, $0.suggests, $0.smartPunctuation, $0.capitalizes, $0.doubleSpacePeriod) = (shortcuts, true, seed % 2 == 0, seed % 5 == 0, true)
            }
            var time = 0.0
            var pressed: [String] = []
            for _ in 0..<120 {
                switch Int.random(in: 0..<30, using: &random) {
                case let key where key < keys.count:
                    pressed.append(keys[key])
                    type(keys[key], on: board, at: &time)
                case 23: board.perform(.undo); pressed.append("UNDO")
                case 24: board.perform(.redo); pressed.append("REDO")
                case 25: if let one = board.suggestions.randomElement(using: &random) { board.accept(one); pressed.append("PICK \(one.text)") }
                case 26: board.engine.deleteWord(in: field); pressed.append("WORD")
                case 27: board.perform(.left); pressed.append("LEFT")
                case 28: board.perform(.right); pressed.append("RIGHT")
                default: board.type(emoji: "👍", base: nil); pressed.append("EMOJI")
                }
                clock.time += 0.3
                board.checkApp()
                let mine = board.engine.text
                guard mine.isKnown, !field.string.hasSuffix(mine.before + (mine.after ?? "")) || mine.owned > mine.before.count else { continue }
                Issue.record("\(seed) after \(pressed.suffix(6)): \(field.string.suffix(40)) is not \(mine.before.suffix(40))")
                return
            }
            #expect(!"\(board.engine.corrector!.memory.counts)".lowercased().contains("popescu"))
        }
    }
}
