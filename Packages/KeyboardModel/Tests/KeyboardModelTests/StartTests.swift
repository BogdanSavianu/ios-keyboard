import Foundation
@testable import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

/// The first word of a sentence is put right like any other, whatever is in the field already.
struct StartTests {
    @Test(arguments: ["", "Bine. ", "Ok! ", "Salut\n"], [false, true])
    func theFirstWordIsPutRight(before: String, again: Bool) {
        var settings = plain
        settings.capitalizes = true
        for (text, wanted) in [("daca vrei ", "Dacă vrei "), ("axeasta politica ", "Această politică "), ("thsi is it ", "This is it ")] {
            let field = Field(again ? "" : before)
            let board = Board(document: field, settings: settings, corrector: WordTests.lists.corrector())
            board.ranksElsewhere = true
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .sentences, smartPunctuation: false))
            var time = 0.0
            // The same keyboard, in a field that was emptied or filled by the app since.
            if again {
                board.type("am fost acolo ", at: &time)
                field.deleteBackward(.max)
                field.insert(before)
                board.sync(InputTraits(autocapitalization: .sentences, smartPunctuation: false))
            }
            board.type(text, at: &time)
            #expect(field.string == before + wanted, "after \(before), again \(again)")
        }
    }
}
