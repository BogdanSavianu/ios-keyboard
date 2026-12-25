@testable import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

/// Looking for an emoji in either language, and what the keys do meanwhile.
struct EmojiSearchTests {
    @Test(arguments: [
        ("inima", "❤️"), ("Inimă", "❤️"), ("heart", "❤️"), ("pisica", "🐈"), ("pisici", "🐈"), ("cat", "🐈"), ("caine", "🐕"), ("birthday", "🎂"),
        ("la multi ani", "🎂"), ("lma", "🎂"), ("ras", "😂"), ("plans", "😭"), ("foc", "🔥"), ("bere", "🍺"), ("masina", "🚗"), ("soare", "☀️"),
        ("romania", "🇷🇴"), ("orca", "🫍"), ("comori", "🪎"), ("pizza", "🍕"), ("treasure", "🪎"),
    ])
    func isFoundAmongTheFirst(query: String, wanted: String) {
        let found = WordLists.emoji.nearest(query, history: EmojiHistory())
        #expect(found.prefix(12).contains(wanted), "\(found.prefix(12))")
    }

    @Test func nonsenseFindsNothing() { #expect(WordLists.emoji.nearest("xqzw", history: EmojiHistory()).isEmpty) }

    @Test func aLetterIsAnsweredQuickly() {
        _ = WordLists.emoji.all.count
        let clock = ContinuousClock()
        var times: [Double] = []
        for word in ["inima rosie", "smiling face", "zambet", "xqzwyyk"] {
            for length in 1...word.count {
                times.append(clock.measure { _ = WordLists.emoji.nearest(String(word.prefix(length)), history: EmojiHistory()) } / .milliseconds(1))
            }
        }
        print("MEASURED emoji search: \(times.sorted()[times.count / 2]) ms, most \(times.max()!) ms")
    }

    private func board(_ field: Field) -> Board {
        let board = Board(document: field, settings: plain, corrector: WordTests.lists.corrector())
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return board
    }

    @Test func theKeysWriteTheSearchAndNothingElse() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("buna ", at: &time)
        let (before, words) = (field.string, board.engine.corrector!.memory.total)
        let keys = board.grid.rows.map { $0.map(\.frame) }
        board.showsEmoji = true
        board.searchEmoji(true)
        #expect(!board.showsEmoji && board.searchesEmoji)
        // The keys never move.
        #expect(board.grid.rows.map { $0.map(\.frame) } == keys)
        board.type("inima x", at: &time)
        board.tap("delete", at: &time)
        #expect(board.emojiQuery == "inima ")
        #expect(field.string == before)
        board.type(emoji: "❤️", base: nil)
        #expect(field.string == before + "❤️")
        #expect(board.searchesEmoji)
        #expect(board.emojiHistory.frequent.first == "❤️")
        // Return ends it, and is no return in the app.
        board.tap("return", at: &time)
        #expect(!board.searchesEmoji && !board.showsEmoji)
        #expect(field.string == before + "❤️")
        board.type("da", at: &time)
        #expect(field.string == before + "❤️da")
        #expect(board.engine.corrector!.memory.total == words)
        #expect(board.engine.corrector!.memory.counts["inima"] == nil)
    }

    /// Return only closes the search: it does not say "Send" meanwhile.
    @Test func returnSaysWhatItDoes() throws {
        let board = board(Field())
        board.sync(InputTraits(returnKind: .send, autocapitalization: .none, smartPunctuation: false, returnRequiresText: true))
        func face() throws -> KeyFace { board.face(of: try #require(board.grid.rows.joined().first { $0.key.action == .return }).key) }
        let sends = try face()
        board.searchEmoji(true)
        let closes = try face()
        #expect(closes != sends)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        #expect(try face() == closes)
        #expect(!board.searchesEmoji)
    }

    @Test func theKeyboardLeavesWhileSearching() {
        let field = Field("a ")
        let board = board(field)
        var time = 0.0
        board.searchEmoji(true)
        board.type("foc", at: &time)
        board.leave()
        #expect(!board.searchesEmoji && !board.showsEmoji)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.type("da", at: &time)
        #expect(field.string == "a da")
    }

    /// The emoji key brings all of them back.
    @Test func theEmojiKeyGoesBack() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.searchEmoji(true)
        board.type("foc", at: &time)
        board.tap("emoji", at: &time)
        #expect(board.showsEmoji && !board.searchesEmoji)
        board.searchEmoji(true)
        #expect(board.emojiQuery.isEmpty)
    }

    /// Held on, delete empties the search and stops there. The message is not in sight then.
    @Test func aHeldDeleteEmptiesTheSearchOnly() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("ne vedem la mare ", at: &time)
        let before = field.string
        board.showsEmoji = true
        board.searchEmoji(true)
        board.type("inima", at: &time)
        board.hold("delete", for: 4, at: &time)
        #expect(board.emojiQuery.isEmpty)
        #expect(field.string == before)
        // Pressed anew, it means the message.
        board.tap("delete", at: &time)
        #expect(field.string == String(before.dropLast()))
    }

    /// The keyboard may stay while another field takes over.
    @Test func anotherFieldEndsTheSearch() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.showsEmoji = true
        board.searchEmoji(true)
        board.type("foc", at: &time)
        board.sync(InputTraits(isPrivate: true))
        #expect(!board.searchesEmoji && !board.showsEmoji)
        board.type("a", at: &time)
        #expect(field.string == "a")
    }

    @Test func leavingShowsNoEmojiFirst() {
        let board = board(Field())
        board.showsEmoji = true
        board.searchEmoji(true)
        var shown = false
        board.changed = { [weak board] in shown = shown || board?.showsEmoji == true }
        board.leave()
        #expect(!shown && !board.searchesEmoji && !board.showsEmoji)
    }
}
