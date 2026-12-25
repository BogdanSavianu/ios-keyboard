import Foundation
@testable import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

/// The words on the real keyboard: what is put right, and how it is taken back.
struct WordTests {
    static let lists = WordLists()

    private func board(_ field: Field, _ change: (inout Settings) -> Void = { _ in }) -> Board {
        var settings = plain
        change(&settings)
        let board = Board(document: field, settings: settings, corrector: Self.lists.corrector())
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
        ("nu stiu ce sa fac ", "nu știu ce să fac "),
        ("as vrea sa merg acasa ", "aș vrea să merg acasă "),
        ("cred ca ai dreptate ", "cred că ai dreptate "),
        ("mai bine ca mine ", "mai bine ca mine "),
        ("i think that this is fine ", "i think that this is fine "),
        ("the cat sat on a mat ", "the cat sat on a mat "),
        ("am un meeting la ora cinci ", "am un meeting la ora cinci "),
        ("ne vedem dupa meeting ", "ne vedem după meeting "),
        ("teh ", "the "), ("dont ", "don't "),
        // A missed space, also where a longer word begins like the two ("nustiuce").
        ("nustiu ", "nu știu "), ("eu nustiu ", "eu nu știu "), ("el chiar nustiu ce ", "el chiar nu știu ce "),
    ])
    func accentsAndSlips(text: String, wanted: String) { #expect(typed(text) == wanted) }

    /// A capital in the middle is where the space was missed, when a name begins there.
    @Test(arguments: [
        ("inBoston", "a trăit ", "în Boston"), ("andMary", "Tom ", "and Mary"), ("cuAndrei", "merg ", "cu Andrei"),
        ("whenI", "that's ", "when I"), ("iPhone", "un ", nil), ("eBay", "pe ", nil), ("macOS", "pe ", nil),
        ("userName", "the ", nil), ("getName", "call ", nil), ("YouTube", "pe ", nil), ("McDonald", "la ", nil),
    ])
    func aNameAfterAMissedSpace(typed: String, before: String, wanted: String?) {
        let word = TypedWord(typed, taps: [], previous: before.split(separator: " ").last.map { $0.lowercased() })
        #expect(Self.lists.corrector().correction(for: word, context: before) == wanted)
    }

    /// Every word is found by its spelling, and spelled back from its number: "you" once came back as "ymu".
    @Test func everyWordIsSpelledBack() {
        let pairs = Self.lists.pairs
        let wrong = (0..<pairs.words).filter { pairs.number(of: pairs.spelling($0).lowercased()) != $0 }
        #expect(wrong.isEmpty, "\(wrong.prefix(5).map(pairs.spelling))")
    }

    @Test(arguments: [("Thank ", "you"), ("vreau ", "să"), ("în același ", "timp")])
    func theObviousNextWordIsOffered(text: String, wanted: String) throws {
        let field = Field()
        let board = board(field)
        var time = 0.0
        field.insert(text)
        board.sync(InputTraits(autocapitalization: .none))
        board.type("", at: &time)
        var job = try #require(board.suggestionJob())
        job.run()
        board.finish(job)
        #expect(board.suggestions.map(\.text).contains(wanted), "\(board.suggestions.map(\.text))")
    }

    @Test func hyphensAreRomanian() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        func hyphen() {
            board.tap("layer", at: &time)
            board.tap("-", at: &time)
            board.tap("layer", at: &time)
        }
        board.type("s", at: &time)
        hyphen()
        board.type("a dus intr", at: &time)
        hyphen()
        board.type("o zi sa", at: &time)
        hyphen()
        board.type("l vada ", at: &time)
        #expect(field.string == "s-a dus într-o zi să-l vadă ")
    }

    @Test func oneTapOnDeleteBringsBackWhatWasTyped() {
        for (text, wanted) in [("nu stie ", "nu stie "), ("teh ", "teh ")] {
            let field = Field()
            let board = board(field)
            var time = 0.0
            board.type(text, at: &time)
            #expect(field.string != wanted)
            board.tap("delete", at: &time)
            #expect(field.string == wanted)
            // It was meant: not changed again.
            board.type(text, at: &time)
            #expect(field.string == wanted + text)
        }
    }

    /// "as" became "aș" only when "vrea" followed: delete takes back that word, and not the next.
    @Test func deleteTakesBackASecondLook() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("as vrea ", at: &time)
        #expect(field.string == "aș vrea ")
        board.tap("delete", at: &time)
        #expect(field.string == "as vrea ")
        board.tap("delete", at: &time)
        #expect(field.string == "as vrea")
    }

    /// Taking back "că" once must not stop it everywhere: both are words.
    @Test func anAccentTakenBackOnceStillComesElsewhere() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("cred ca ", at: &time)
        #expect(field.string == "cred că ")
        board.tap("delete", at: &time)
        #expect(field.string == "cred ca ")
        board.type("mine stiu ca ", at: &time)
        #expect(field.string == "cred ca mine știu că ")
    }

    @Test func aSuggestionTakesThePlaceOfTheWord() throws {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("nu st", at: &time)
        var job = try #require(board.suggestionJob())
        job.run()
        board.finish(job)
        #expect(board.suggestions.first == Suggestion("st", .literal))
        let word = try #require(board.suggestions.first { $0.text == "știu" })
        board.accept(word)
        #expect(field.string == "nu știu ")
        board.type("ce", at: &time)
        #expect(field.string == "nu știu ce")
    }

    @Test func nothingIsCorrectedWhereItIsNotWanted() {
        for change in [{ (settings: inout Settings) in settings.corrects = false }] {
            let field = Field()
            var time = 0.0
            board(field, change).type("nu stiu teh ", at: &time)
            #expect(field.string == "nu stiu teh ")
        }
        let field = Field()
        let board = board(field)
        board.sync(InputTraits(kind: .email, autocapitalization: .none, autocorrection: false, isPrivate: true))
        var time = 0.0
        board.type("stiu ", at: &time)
        #expect(field.string == "stiu ")
        #expect(board.engine.corrector!.memory.total == 0)
        #expect(!board.showsSuggestions)
    }
}

struct KeptTests {
    private let board: Board
    private let field = Field()

    init() {
        var settings = plain
        settings.keepsLog = true
        board = Board(document: field, settings: settings, corrector: WordTests.lists.corrector())
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
    }

    @Test func theLogHasWhatWasChangedAndOnlyThat() throws {
        var time = 0.0
        board.type("as vrea ", at: &time)
        board.tap("delete", at: &time)
        board.type("nu stiu ce ", at: &time)
        var log = CorrectionLog()
        let taken = board.takeLog()
        log.add(taken.outcomes, tally: taken.tally, keys: taken.keys)
        #expect(log.words == 5)
        #expect(log.corrected == 2)
        #expect(log.takenBack == 1)
        #expect(log.entries.map(\.word.kind) == [.revised, .takenBack, .corrected])
        let first = try #require(log.entries.last?.word)
        #expect((first.typed, first.became, first.before) == ("stiu", "știu", "nu"))
        #expect(first.taps.map(\.key) == ["s", "t", "i", "u"])
        #expect(log.entries.first?.word.typed == "as")
        #expect(board.takeLog().outcomes.isEmpty)
        // "nu", "ce" and "vrea" were not changed: they are nowhere.
        let written = String(decoding: try JSONEncoder().encode(log.entries.map(\.word.typed)), as: UTF8.self)
        #expect(!written.contains("vrea"))
    }

    @Test func aWordFixedByHandIsInTheLog() throws {
        var time = 0.0
        board.type("casa ", at: &time)
        for _ in 0..<5 { board.tap("delete", at: &time) }
        board.type("masa ", at: &time)
        let words = board.takeLog().outcomes.filter { $0.kind == .byHand }
        #expect(words.map(\.typed) == ["casa"])
        #expect(words.map(\.became) == ["masa"])
    }

    @Test func nothingFromAPrivateField() {
        var time = 0.0
        board.sync(InputTraits(autocapitalization: .none, isPrivate: true))
        board.type("stiu ce as vrea ", at: &time)
        #expect(board.takeLog().outcomes.isEmpty)
        board.settings.keepsLog = false
        board.sync(InputTraits(autocapitalization: .none))
        board.type("stiu ", at: &time)
        #expect(board.takeLog().outcomes.isEmpty)
    }

    @Test func theNewerCopyIsRead() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (shared, own) = (folder.appending(path: "shared"), folder.appending(path: "own"))
        // No Full Access yet: only its own folder can be written.
        let blocked = URL(filePath: "/dev/null/nowhere")
        KeptFile<[String]>("a", shared: blocked, own: own).write(.init(["one"]))
        #expect(KeptFile<[String]>("a", shared: shared, own: own).read() == ["one"])
        var copy = try #require(KeptFile<[String]>("a", shared: shared, own: own).copy())
        copy.value = ["two"]
        KeptFile<[String]>("a", shared: shared, own: own).write(copy)
        #expect(KeptFile<[String]>("a", shared: shared, own: own).read() == ["two"])
    }

    @Test func aKeyboardThatNeverLeftWasEnded() {
        var health = Health()
        let old = Health.Mark(process: "a", isOpen: true)
        let slow = Health.Mark(process: "b", isOpen: false)
        health.mark(old)
        health.mark(slow)
        let found = health.marks
        health.mark(Health.Mark(process: "c", isOpen: true))
        // One was only slow to leave.
        health.unmark(process: "b")
        health.settle(found)
        #expect(health.ended.count == 1)
        #expect(health.failedToStart.isEmpty)
        #expect(health.marks.map(\.process) == ["c"])
    }

    @Test func healthSavedBeforeCanStillBeRead() throws {
        // As it was written before the memory was told apart by moment.
        let old = #"{"opened":57,"starts":[],"failedToStart":[],"ended":[],"memoryWarnings":8,"marks":[],"light":{"4":{"pictures":9,"late":1}}}"#
        var health = try JSONDecoder().decode(Health.self, from: Data(old.utf8))
        #expect(health.opened == 57 && health.memory(at: .shown) == nil && health.rereading == nil)
        health.note(Health.Memory(megabytes: 51, graphics: 12), at: .shown)
        health.drew(100, late: 3, passed: 2)
        health.drew(50, late: 1, passed: 2)
        let again = try JSONDecoder().decode(Health.self, from: JSONEncoder().encode(health))
        #expect(again.memory(at: .shown)?.graphics == 12)
        #expect(again.light(passed: 2)?.pictures == 150 && again.light(passed: 2)?.late == 4)
        #expect(again.light(passed: 3) == nil)
        // Before the fast ones were counted.
        #expect(again.light(passed: 4)?.pictures == 9 && again.light(passed: 4)?.rate == nil)
        health.drew(60, late: 0, quick: 60, quickTime: 0.5, passed: 4)
        #expect(health.light(passed: 4)?.rate == 120)
    }
}

/// Going back and writing a word again teaches as much as undoing.
struct RewritingTests {
    private func start() -> (Board, Field) {
        let field = Field()
        let board = Board(document: field, settings: plain, corrector: WordTests.lists.corrector())
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return (board, field)
    }

    /// "teh" becomes "the", which is noticed a word later. All of it is deleted and typed again.
    @Test func typedAgainTheSameItStays() {
        let (board, field) = start()
        var time = 0.0
        board.type("teh dog ", at: &time)
        #expect(field.string == "the dog ")
        for _ in 0..<8 { board.tap("delete", at: &time) }
        #expect(field.string.isEmpty)
        board.type("teh ", at: &time)
        #expect(field.string == "teh ")
        board.type("dog ", at: &time)
        #expect(field.string == "teh dog ")
        // And from now on.
        board.type("teh ", at: &time)
        #expect(field.string == "teh dog teh ")
    }

    @Test func whatWasWrongIsNotPutInAgain() throws {
        let (board, field) = start()
        var time = 0.0
        board.type("wrod is ", at: &time)
        let first = try #require(field.string.split(separator: " ").first).description
        #expect(first != "wrod")
        for _ in 0..<field.string.count { board.tap("delete", at: &time) }
        board.type("wrpd is ", at: &time)
        #expect(!field.string.hasPrefix(first + " "))
    }

    /// The caret is put into an older word, which is deleted and typed again, and then the caret goes elsewhere.
    @Test func anOlderWordFixedByTappingIntoIt() {
        let (board, field) = start()
        var time = 0.0
        board.type("teh cat sat ", at: &time)
        #expect(field.string == "the cat sat ")
        field.moveCursor(by: 3 - field.cursor)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        for _ in 0..<3 { board.tap("delete", at: &time) }
        board.type("teh", at: &time)
        field.moveCursor(by: 100)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        #expect(field.string == "teh cat sat ")
        #expect(board.engine.corrector!.memory.isKept("teh"))
        board.type("teh ", at: &time)
        #expect(field.string == "teh cat sat teh ")
    }

    /// Letters changed inside an older word, without deleting all of it.
    @Test func aLetterChangedInAnOlderWord() {
        let (board, field) = start()
        var time = 0.0
        board.type("o zgubix mica ", at: &time)
        #expect(field.string == "o zgubix mică ")
        field.moveCursor(by: 8 - field.cursor)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.tap("delete", at: &time)
        board.type("k", at: &time)
        field.moveCursor(by: 100)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        #expect(field.string == "o zgubik mică ")
        #expect(board.engine.corrector!.memory.fixes?["zgubix"] == ["zgubik": 1])
    }

    /// A real word replaced by another was a change of mind, not a slip.
    @Test func aChangeOfMindTeachesNothingWrong() {
        let (board, field) = start()
        var time = 0.0
        board.type("casa ", at: &time)
        for _ in 0..<5 { board.tap("delete", at: &time) }
        board.type("masa ", at: &time)
        #expect(field.string == "masa ")
        #expect(board.engine.corrector!.memory.fixes == nil)
        board.type("casa ", at: &time)
        #expect(field.string == "masa casa ")
    }
}
