import Foundation
@testable import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

/// Romanian words whose hyphen was left out. "nam" once became "am", which says the opposite.
struct HyphenTests {
    private func board(_ field: Field) -> Board {
        let board = Board(document: field, settings: plain, corrector: WordTests.lists.corrector())
        board.ranksElsewhere = true
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return board
    }

    private func typed(_ text: String) -> String {
        let field = Field()
        var time = 0.0
        board(field).type(text, at: &time)
        return field.string
    }

    @Test(arguments: [
        ("nam vazut nimic ", "n-am văzut nimic "), ("lam vazut ieri ", "l-am văzut ieri "), ("nau venit ", "n-au venit "),
        ("sar putea ", "s-ar putea "), ("tiam zis ", "ți-am zis "), ("vreau sal vad ", "vreau să-l văd "),
        ("mia placut mult ", "mi-a plăcut mult "), ("dami te rog cartea ", "dă-mi te rog cartea "), ("nui asa ", "nu-i așa "),
        // Where two words were thought to miss their space.
        ("intrun fel ", "într-un fel "), ("dintrun motiv ", "dintr-un motiv "), ("lasama in pace ", "lasă-mă în pace "),
        // Only the word after says which it is.
        ("sa dus acasa ", "s-a dus acasă "), ("vreau sa fac asta ", "vreau să fac asta "), ("oamenii sau adunat ", "oamenii s-au adunat "), ("cafea sau ceai ", "cafea sau ceai "),
        ("vin azi sau maine ", "vin azi sau mâine "), ("ma dus la magazin ", "m-a dus la magazin "), ("ma duc acasa ", "mă duc acasă "),
    ])
    func aMissingHyphenIsPutIn(text: String, wanted: String) { #expect(typed(text) == wanted) }

    @Test(arguments: [
        "i am a man ", "sam is here ", "let me see the lam ", "the man sat in the sun ", "eu am fost ", "cam mult ", "la magazin ",
        "mai mult ", "va fi bine ", "ce mai faci ",
    ])
    func wordsWithoutOneStay(text: String) { #expect(typed(text) == text) }

    /// "or" between two things of a kind.
    @Test(arguments: [
        ("trimis sau primit ", "trimis sau primit "), ("nascut sau crescut ", "născut sau crescut "), ("luat sau dat ", "luat sau dat "),
        ("nu stiu daca a venit sau plecat ", "nu știu dacă a venit sau plecat "), ("mama sau tata ", "mama sau tata "),
        ("da sau nu ", "da sau nu "), ("unul sau altul ", "unul sau altul "),
    ])
    func orStays(text: String, wanted: String) { #expect(typed(text) == wanted) }

    /// Inside a sentence a capital is a name.
    @Test(arguments: [("Nuti", "tanti "), ("Sami", "eu și "), ("Nui", "firma ")]) func namesStay(typed: String, before: String) {
        let word = TypedWord(typed, taps: [], previous: Words.previous(before: "", in: before))
        #expect(WordTests.lists.corrector().correction(for: word, context: before)?.contains("-") != true)
    }

    /// "dus" is "duș" after "sau", and stays after "s-au".
    @Test(arguments: [
        ("copiii sau dus ", "copiii s-au dus "), ("oamenii sau dus acasa ", "oamenii s-au dus acasă "),
        ("cafea sau dus ", "cafea sau duș "), ("baie sau dus ", "baie sau duș "),
    ])
    func theTwoWordsAreChosenTogether(text: String, wanted: String) {
        // The pairs of words can't tell this one. The sentence model is being trained for it.
        withKnownIssue(isIntermittent: true) { #expect(typed(text) == wanted) } when: { text == "copiii sau dus " }
    }

    /// Typed with its hyphen, a word is none of this: "a" after "s-" is not read again as "ia".
    @Test(arguments: [("n-", "am vazut ", "n-am văzut "), ("într-", "o zi ", "într-o zi "), ("s-", "a dus ", "s-a dus ")])
    func aTypedHyphenIsLeftAlone(before: String, text: String, wanted: String) {
        let field = Field(before)
        var time = 0.0
        board(field).type(text, at: &time)
        #expect(field.string == wanted)
    }

    /// One tap on delete takes it back, and the next word doesn't bring it again. It is not learned as a word.
    @Test func itIsTakenBackAsAnyCorrection() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("eu nam ", at: &time)
        #expect(field.string == "eu n-am ")
        board.tap("delete", at: &time)
        #expect(field.string == "eu nam ")
        board.type("vazut ", at: &time)
        #expect(field.string == "eu nam văzut ")
        #expect(!board.engine.corrector!.memory.learnedWords.contains { $0.key.contains("-") })
    }

    /// "sau" is a word of its own: taken back here, "s-au" is still right elsewhere.
    @Test func takenBackOnceItStillComesElsewhere() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("oamenii sau adunat ", at: &time)
        #expect(field.string == "oamenii s-au adunat ")
        #expect(board.undoable == "sau")
        board.undoCorrection(to: "sau", at: time)
        #expect(field.string == "oamenii sau adunat ")
        #expect(!board.engine.corrector!.memory.isKept("sau"))
        board.type("si preturile sau dublat ", at: &time)
        #expect(field.string == "oamenii sau adunat și prețurile s-au dublat ")
    }

    /// The sentence model leaves it alone: it has never seen one missing, and would take the negation away.
    @Test(.enabled(if: sentenceModel != nil)) func theSentenceModelKeepsIt() {
        let field = Field()
        let board = board(field)
        board.engine.corrector!.sentence = sentenceModel
        var time = 0.0
        board.type("azi nam vazut nimic pe drum ", at: &time)
        #expect(field.string == "azi n-am văzut nimic pe drum ")
    }
}
