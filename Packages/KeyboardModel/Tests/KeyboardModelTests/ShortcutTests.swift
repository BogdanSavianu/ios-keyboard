import Foundation
@testable import KeyboardCore
import Testing

@testable import KeyboardModel

/// A few signs become a longer text, once, and one tap on delete brings them back.
struct ShortcutTests {
    static let own = [
        Shortcut(typed: "@@", text: "ana.pop@example.com"), Shortcut(typed: "vb", text: "vorbim mai târziu"),
        Shortcut(typed: "adr", text: "Strada Lungă 5\nCluj"), Shortcut(typed: "!a", text: "one"), Shortcut(typed: "!ab", text: "two"),
        Shortcut(typed: ";;", text: "a"), Shortcut(typed: ";;x", text: "b"), Shortcut(typed: "@", text: "never at once"),
    ]
    var mail: String { "ana.pop@example.com" }

    func board(
        _ field: any TextDocument, traits: InputTraits = InputTraits(autocapitalization: .none), clock: Hand = Hand(), _ change: (inout Settings) -> Void = { _ in }
    ) -> Board {
        var settings = plain
        settings.shortcuts = Self.own
        change(&settings)
        let board = Board(document: field, settings: settings, corrector: WordTests.lists.corrector(), clock: { clock.time })
        board.layOut(places[0])
        board.sync(traits)
        return board
    }

    /// Letters are tapped. Signs go in as if from their own keys, which are on another layer.
    func type(_ text: String, on board: Board, at time: inout Double) {
        for letter in text {
            switch letter {
            case " ": board.tap("space", at: &time)
            case "\n": board.tap("return", at: &time)
            case "<": board.tap("delete", at: &time)
            case _ where letter.isASCII && letter.isLowercase: board.tap(String(letter), at: &time)
            default:
                board.engine.handle(.type(Key(.character(String(letter))), Tap(x: 0, y: 0, key: String(letter))), in: board.document)
                board.sync(board.engine.traits)
            }
        }
    }

    func typed(_ text: String, traits: InputTraits = InputTraits(autocapitalization: .none), _ change: (inout Settings) -> Void = { _ in }) -> String {
        let field = Field()
        let board = board(field, traits: traits, change)
        var time = 0.0
        type(text, on: board, at: &time)
        return field.string
    }

    @Test func signsAreReplacedAtOnceAndLettersWithTheSpace() {
        #expect(typed("scrie la @@") == "scrie la \(mail)")
        #expect(typed("@@ pa") == "\(mail) pa", "nothing in it is corrected")
        #expect(typed("vb") == "vb")
        #expect(typed("vb ") == "vorbim mai târziu ")
        #expect(typed("ok vb.") == "ok vorbim mai târziu.")
        #expect(typed("vb\n") == "vorbim mai târziu\n")
        #expect(typed("adr ") == "Strada Lungă 5\nCluj ")
    }

    /// "compania" for the "com" of an address would only spoil it.
    @Test func theBarOffersNothingForTheTextOfAShortcut() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        type("scrie la @@", on: board, at: &time)
        #expect(field.string == "scrie la \(mail)" && board.engine.suggestions.isEmpty)
        type(" ca", on: board, at: &time)
        #expect(!board.engine.suggestions.isEmpty, "the next word has its own again")
    }

    @Test func onlyWholeOnesAtTheStartOfAWord() {
        #expect(typed("a@@") == "a@@")
        #expect(typed("vbx@") == "vbx@")
        #expect(typed("(@@") == "(\(mail)")
        // "!ab" begins like "!a", and an address like "@".
        #expect(typed("!a") == "!a")
        #expect(typed("!a ") == "one ")
        #expect(typed("!ab ") == "two ")
        #expect(typed(";;") == ";;")
        #expect(typed(";;x ") == "b ")
        #expect(typed("@ana") == "@ana")
    }

    @Test func oneDeleteBringsItBackAndItStays() {
        #expect(typed("@@<") == "@@")
        #expect(typed("@@< ") == "@@ ")
        #expect(typed("vb <") == "vb ")
        #expect(typed("vb << ") == "vb ", "neither the shortcut nor a correction")
        #expect(typed("adr. <<") == "Strada Lungă 5\nCluj", "after another sign delete is delete")
        #expect(typed("vb < vb ") == "vb  vorbim mai târziu ", "the next one is meant")
        #expect(typed("@@<<@") == mail, "written again")
    }

    @Test func notInPasswordsAndNotInTheMiddleOfAnAddress() {
        #expect(typed("@@", traits: InputTraits(autocapitalization: .none, isPrivate: true, takesShortcuts: false)) == "@@")
        #expect(typed("vb ", traits: InputTraits(autocapitalization: .none, takesShortcuts: false)) != "vorbim mai târziu ")
        let address = InputTraits(kind: .email, autocapitalization: .none, isPrivate: true)
        #expect(typed("@@", traits: address) == mail)
        #expect(typed("vb.", traits: address) == "vb.")
    }

    /// What was typed before it is ours, what the app put there is not.
    @Test func onlyWhatWasTypedHere() {
        let field = Field("@")
        let board = board(field)
        var time = 0.0
        type("@", on: board, at: &time)
        #expect(field.string == "@@")
    }

    @Test func theBarShowsWhatTheSpaceWillWrite() {
        let field = Field()
        let board = board(field) { $0.suggests = true }
        var time = 0.0
        type("vb", on: board, at: &time)
        #expect(board.suggestions == [Suggestion("vb", .literal), Suggestion("vorbim mai târziu", .shortcut)])
        board.accept(board.suggestions[1])
        #expect(field.string == "vorbim mai târziu ")
        type("<vb", on: board, at: &time)
        #expect(field.string == "vb vb")
        board.accept(board.suggestions[0])
        #expect(field.string == "vb vb ")
    }

    /// It may be an address or a phone number: it is in no list of words and in no log.
    @Test func nothingOfItIsLearnedOrLogged() throws {
        let field = Field()
        let board = board(field) { $0.keepsLog = true }
        let before = try #require(board.engine.corrector).memory
        var time = 0.0
        type("@@ @@< ", on: board, at: &time)
        #expect(field.string == "\(mail) @@ ")
        let after = try #require(board.engine.corrector).memory
        #expect(after.counts == before.counts && after.following == before.following && after.kept == before.kept && after.fixes == before.fixes)
        #expect(after.touches == before.touches)
        #expect(board.takeLog().outcomes.isEmpty)
    }

    @Test func thoseOfTheSystemComeAfterOnesOwn() {
        let field = Field()
        let board = board(field)
        board.systemShortcuts = [Shortcut(typed: "VB", text: "no"), Shortcut(typed: "omw", text: "On my way!")]
        var time = 0.0
        type("vb omw ", on: board, at: &time)
        #expect(field.string == "vorbim mai târziu On my way! ")
        board.settings.usesSystemShortcuts = false
        type("omw ", on: board, at: &time)
        #expect(!field.string.hasSuffix("On my way! On my way! "))
    }

    @Test func aLongOneGoesInWholeAndComesBack() {
        let long = String(repeating: "Bună ziua, ", count: 45)
        #expect(typed("bz ") { $0.shortcuts = [Shortcut(typed: "bz", text: long)] } == long + " ")
        #expect(typed("bz <") { $0.shortcuts = [Shortcut(typed: "bz", text: long)] } == "bz ")
    }

    @Test func theyAreKeptAndPutBack() throws {
        var settings = Settings()
        (settings.shortcuts, settings.usesSystemShortcuts) = (Self.own, false)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)) == settings)
        #expect(!settings.isUsual(.shortcuts))
        settings.reset(.shortcuts)
        #expect(settings == Settings())
        let partly = try JSONDecoder().decode(Settings.self, from: Data(#"{"shortcuts":[{"typed":"a"},{"typed":"@@","text":"x"}]}"#.utf8))
        #expect(partly.shortcuts == [Shortcut(typed: "@@", text: "x")])
    }

    /// Looked for after each letter, so it has to cost nothing.
    @Test func manyCostNothing() {
        let many = Shortcuts((0..<300).map { Shortcut(typed: "short\($0)", text: "\($0)") })
        let text = String(repeating: "some words before it ", count: 50) + "short299"
        let clock = ContinuousClock()
        let time = clock.measure { for _ in 0..<1000 { _ = many.ending(text, atOnce: false) } }
        print("MEASURED looking for one of 300 shortcuts: \(time / 1000)")
        #expect(many.ending(text, atOnce: false)?.text == "299" && time < .milliseconds(200))
    }
}
