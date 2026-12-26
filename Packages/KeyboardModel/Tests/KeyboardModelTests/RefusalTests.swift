import Foundation
import Testing

@testable import KeyboardCore
@testable import KeyboardModel

/// Words that somebody removed from the suggestions.
struct RefusalTests {
    private func board(_ field: Field) -> Board {
        let board = Board(document: field, settings: plain, corrector: WordTests.lists.corrector())
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return board
    }

    @Test func aRemovedWordIsNeitherOfferedNorPutIn() throws {
        let field = Field(), board = board(field)
        var time = 0.0
        board.type("becaus", at: &time)
        let because = try #require(board.suggestions.first { $0.text == "because" })
        board.refuse(because)
        #expect(!board.suggestions.contains { $0.text == "because" })
        #expect(field.string == "becaus")
        board.type(" ", at: &time)
        #expect(!field.string.contains("because"))
        // Whoever types it means it.
        board.type("because ", at: &time)
        #expect(field.string.hasSuffix(" because "))
        board.type("becau", at: &time)
        #expect(!board.suggestions.contains { $0.text == "because" })
        let memory = try #require(board.engine.corrector?.memory)
        let kept = try JSONDecoder().decode(TypingMemory.self, from: JSONEncoder().encode(memory))
        #expect(kept.unwanted == ["because"])
    }

    @Test func theAppBringsItBack() throws {
        let field = Field(), board = board(field)
        var time = 0.0
        board.type("becau", at: &time)
        board.refuse(try #require(board.suggestions.first { $0.text == "because" }))
        board.engine.corrector?.changeMemory { $0.forget(TypingMemory.refusal(of: "because")) }
        board.type("s", at: &time)
        #expect(board.suggestions.contains { $0.text == "because" })
        #expect(board.engine.corrector?.memory.unwanted == nil)
    }

    @Test func aWordOfOnesOwnStaysOnesOwn() {
        var memory = TypingMemory()
        memory.keep("Zorbu")
        memory.refuse("zorbu")
        #expect(memory.isKept("zorbu") && memory.isUnwanted("Zorbu"))
    }

    /// One it knows only since it was typed a few times, and never offered to keep.
    @Test func aLearnedWordIsNotCorrectedOnceRemoved() throws {
        let field = Field(), board = board(field)
        var time = 0.0
        board.engine.corrector?.changeMemory { for _ in 0..<5 { $0.record("becausr", after: "") } }
        board.type("becaus", at: &time)
        board.refuse(try #require(board.suggestions.first { $0.text == "becausr" }))
        #expect(!board.suggestions.contains { $0.text == "becausr" })
        board.type("r ", at: &time)
        #expect(field.string == "becausr ")
    }

    /// Without Full Access the app can't list it.
    @Test func pickingItAsTypedBringsItBack() throws {
        let field = Field(), board = board(field)
        var time = 0.0
        board.type("becau", at: &time)
        board.refuse(try #require(board.suggestions.first { $0.text == "because" }))
        board.type("se", at: &time)
        board.accept(try #require(board.suggestions.first { $0.text == "because" && $0.kind == .literal }))
        #expect(board.engine.corrector?.memory.unwanted == nil)
    }

    @Test func aPrivateFieldKeepsNone() throws {
        let field = Field(), board = board(field)
        var time = 0.0
        board.type("becau", at: &time)
        let because = try #require(board.suggestions.first { $0.text == "because" })
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false, isPrivate: true))
        board.refuse(because)
        #expect(!board.keepsRefusals && board.engine.corrector?.memory.unwanted == nil)
    }

    /// Two keyboards of ours can be open in two apps, and the one that saved last counts.
    @Test func aRemovedWordOutlivesAnotherCopy() {
        typealias Copy = KeptFile<TypingMemory>.Copy
        var mine = TypingMemory()
        mine.refuse("because")
        let last = Copy(TypingMemory())
        var other = last
        other.saves = 5
        other.value.refuse("the")
        var merged = other
        let hasMore = merged.keepRefusals(of: mine, since: last)
        #expect(hasMore && merged.value.unwanted == ["because", "the"])
        let again = merged.keepRefusals(of: mine, since: last)
        #expect(!again)
        // The app has deleted something since, maybe this.
        other.obeyed = 1
        let afterDeleting = other.keepRefusals(of: mine, since: last)
        #expect(!afterDeleting && other.value.unwanted == ["the"])
        // Or everything.
        var cleared = Copy(clears: 1, TypingMemory())
        let afterClearing = cleared.keepRefusals(of: mine, since: last)
        #expect(!afterClearing && cleared.value.unwanted == nil)
    }

    @Test func onlyWordsOfOursCanBeRemoved() {
        #expect(!Board.canRefuse(Suggestion("teh", .literal)))
        #expect(!Board.canRefuse(Suggestion("my address", .shortcut)))
        #expect(!Board.canRefuse(Suggestion("stick work", .candidate)))
        #expect(Board.canRefuse(Suggestion("the", .correction)))
    }
}
