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

    /// Memory that grows from one opening to the next is seen, also after iOS ended that keyboard.
    @Test func theMemoryOfEachOpeningIsKept() throws {
        var health = Health()
        for megabytes in [46.0, 60, 119] { health.opened(with: Health.Memory(megabytes: megabytes, graphics: 5), isNew: megabytes == 46) }
        health.opened(with: Health.Memory(megabytes: 45, graphics: 5), isNew: true)
        let kept = try JSONDecoder().decode(Health.self, from: JSONEncoder().encode(health))
        let (now, before) = (try #require(kept.openings), try #require(kept.openingsBefore))
        #expect((now.count, now.first.megabytes, now.last.megabytes) == (1, 45, 45))
        #expect((before.count, before.first.megabytes, before.last.megabytes) == (3, 46, 119))
    }

    /// iOS writes nothing down when it ends a keyboard for its memory, so our own note has to say what took it.
    @Test func whatTookTheMemoryIsKept() throws {
        func short(_ megabytes: Double, _ process: String = "a", graphics: Double = 5, warnings: Int = 1, open: Set<Health.Part> = []) -> Health.Shortage {
            let now = Health.Memory(megabytes: megabytes, graphics: graphics, kinds: ["Surfaces": graphics, "Small pieces": megabytes - graphics, "Code": 3])
            return Health.Shortage(process: process, now: now, left: 176 - megabytes, warnings: warnings, open: open, keyboards: 2, awake: 1)
        }
        var health = Health()
        health.ranShort(short(141, graphics: 40, open: [.light]))
        health.ranShort(short(160, graphics: 59, warnings: 90, open: [.emoji]))
        health.ranShort(short(120, warnings: 9))
        // Another one, later: the phone was short, not we.
        health.ranShort(short(40, "b", warnings: 2))
        let kept = try JSONDecoder().decode(Health.self, from: JSONEncoder().encode(health))
        let worst = try #require(kept.shortage)
        #expect((worst.first.megabytes, worst.most.megabytes, worst.left, worst.warnings) == (141, 160, 16, 100))
        #expect(worst.open == [.emoji] && worst.keyboards == 2 && worst.awake == 1)
        #expect(kept.memoryWarnings == 102)
        let growth = worst.most.growth(since: Health.Memory(megabytes: 16, graphics: 1, kinds: ["Surfaces": 1, "Small pieces": 100, "Code": 3]))
        #expect(growth.map(\.kind) == ["Surfaces", "Small pieces"])
        #expect(growth.first?.from == 1 && growth.first?.to == 59)
        #expect((Health.kind(88), Health.kind(100), Health.kind(7), Health.kind(200)) == ("Surfaces", "Metal", "Small pieces", "Kind 200"))
    }

    /// iOS got it ready right after an install, and it was shown four minutes later.
    @Test func onlyTheWaitForIOSIsLeftOutOfAStart() {
        func start(_ asked: Double, _ ready: Double, _ appears: Double, _ shown: Double) -> Double {
            var clock = Health.Clock(process: 1000)
            clock.waited(until: 1000 + asked)
            clock.worked(until: 1000 + ready)
            clock.waited(until: 1000 + appears)
            clock.worked(until: 1000 + shown)
            return (clock.seconds * 1000).rounded() / 1000
        }
        #expect(start(0.2, 0.3, 245, 245.2) == 0.5)
        #expect(start(0.2, 0.3, 0.4, 0.5) == 0.5)
        // Our own code was slow: that has to be seen.
        #expect(start(0.2, 7, 7.1, 14) == 14)
        // Somebody set the time back.
        #expect(start(0.2, 0.3, -3600, -3599.8) == 0.5)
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
        // Numbers of two builds are never mixed.
        health.use(build: "1")
        #expect(health.light(passed: 4) == nil && health.build == "1")
        health.drew(60, late: 0, passed: 2)
        health.use(build: "1")
        #expect(health.light(passed: 2)?.pictures == 60)
    }
}

/// Going back and writing a word again teaches as much as undoing.
struct RewritingTests {
    private func start(_ corrector: Corrector = WordTests.lists.corrector(), keepsLog: Bool = false, field: Field = Field()) -> (Board, Field) {
        var settings = plain
        settings.keepsLog = keepsLog
        let board = Board(document: field, settings: settings, corrector: corrector)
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

    /// A tap into an older word, then another one from the bar: what we made of it was wrong, and is not made again.
    @Test(arguments: ["typed", "other"])
    func anotherWordPickedForAnOlderOne(which: String) throws {
        let (board, field) = start(keepsLog: true)
        var time = 0.0
        board.type("a wrod is ", at: &time)
        let made = try #require(field.string.split(separator: " ").dropFirst().first).description
        #expect(made != "wrod")
        field.moveCursor(by: 4 - field.cursor)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        #expect(board.suggestions.map(\.text).prefix(2) == [made, "wrod"])
        let pick = try #require(which == "typed" ? board.suggestions.dropFirst().first : board.suggestions.dropFirst(2).first)
        _ = board.takeLog()
        board.accept(pick)
        #expect(field.string == "a \(pick.text) is ")
        let logged = try #require(board.takeLog().outcomes.first)
        #expect(logged.typed == "wrod" && logged.kind == (which == "typed" ? .takenBack : .picked))
        #expect(!logged.taps.isEmpty)
        let memory = board.engine.corrector!.memory
        #expect(memory.fix("wrod", made) < 0)
        #expect(memory.count(of: made) == 0)
        #expect(memory.count(of: pick.text) == 1)
        field.moveCursor(by: 100)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.type("a wrod is ", at: &time)
        #expect(field.string == "a \(pick.text) is a \(pick.text) is ")
    }

    /// A word that was right and is picked anew teaches nothing about its letters.
    @Test func anotherWordPickedForARightOne() throws {
        let (board, field) = start()
        var time = 0.0
        board.type("o casa mare ", at: &time)
        let made = field.string
        field.moveCursor(by: 6 - field.cursor)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        let pick = try #require(board.suggestions.dropFirst().last)
        board.accept(pick)
        #expect(field.string != made)
        board.type("", at: &time)
        #expect((board.engine.corrector!.memory.fixes ?? [:]).values.allSatisfy { $0.values.allSatisfy { abs($0) <= 1 } })
    }

    /// What is left of a word while it is changed was never typed as a word.
    @Test func theRestOfAWordBeingChangedIsNoSlip() throws {
        let (board, field) = start(keepsLog: true)
        var time = 0.0
        board.type("un copil mic ", at: &time)
        field.moveCursor(by: 8 - field.cursor)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        board.tap("delete", at: &time)
        #expect(field.string == "un copi mic ")
        _ = board.takeLog()
        board.accept(try #require(board.suggestions.first { $0.text == "copil" }))
        #expect(field.string == "un copil mic ")
        #expect(board.engine.corrector!.memory.fix("copi", "copil") == 0)
        #expect(board.takeLog().outcomes.isEmpty)
    }

    /// The first word of a field, taken back to the caret and changed: it is forgotten once, not twice.
    @Test func aPickedWordIsForgottenOnce() throws {
        let (board, field) = start()
        var time = 0.0
        board.type("casa mea ", at: &time)
        let corrector = board.engine.corrector!
        for _ in 0..<3 { corrector.record("cas", after: "", earlier: nil) }
        let (second, other) = start(corrector)
        time += 10
        second.type("cas ", at: &time)
        #expect(other.string == "cas ")
        #expect(corrector.memory.count(of: "cas") == 4)
        second.tap("delete", at: &time)
        let instead = try #require(second.suggestions.first { $0.text != "cas" })
        second.accept(instead)
        #expect(other.string == instead.text + " ")
        #expect(corrector.memory.count(of: "cas") == 3)
        #expect(field.string == "casa mea ")
    }

    /// The list of one's own words is kept while they are typed. It must find what a list made anew would.
    @Test func ownWordsAreFoundAsTheyCome() {
        let (kept, fresh) = (WordTests.lists.corrector(), WordTests.lists.corrector())
        let words = ["npcx", "Zorela", "zorela", "idk", "casa", "brbx", "Brbx", "x2q", "ngl"]
        var random = SplitMix(7)
        var found = Set<String>()
        for step in 0..<400 {
            let word = words.randomElement(using: &random)!
            if Int.random(in: 0..<5, using: &random) < 2 { kept.forget(word, after: nil) } else { kept.record(word, after: nil, earlier: nil) }
            fresh.changeMemory { $0 = kept.memory }
            func offered(_ corrector: Corrector) -> Set<String> {
                Set(words.flatMap { word in
                    corrector.ranked(TypedWord(String(word.dropLast()))).map(\.word).filter(words.contains)
                })
            }
            let (mine, anew) = (offered(kept), offered(fresh))
            #expect(mine == anew, "after \(step) words")
            found.formUnion(mine)
        }
        #expect(found.isSuperset(of: ["npcx", "Zorela", "zorela", "idk", "ngl"]))
    }

    /// The same word twice: the one that was changed is not mistaken for the other.
    @Test func theSameWordTwiceIsKeptApart() throws {
        let (board, field) = start()
        var time = 0.0
        board.type("unu frumso doi frmos ", at: &time)
        let words = field.string.split(separator: " ").map(String.init)
        try #require(words[1] == words[3] && words[1] != "frumso")
        for (at, typed) in [(1, "frumso"), (3, "frmos")] {
            field.moveCursor(by: words[0...at].joined(separator: " ").count - field.cursor)
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            #expect(board.suggestions.dropFirst().first?.text == typed)
            if at == 1 {
                board.accept(try #require(board.suggestions.dropFirst().first))
                #expect(field.string.hasPrefix("unu frumso doi \(words[3])"))
            }
        }
    }

    /// The same word elsewhere was not typed the way this one was, or not by us.
    @Test func whatWasTypedElsewhereIsNotOffered() throws {
        let field = Field("ce frumos e. ")
        let (board, _) = start(field: field)
        var time = 0.0
        board.type("mai frumso ", at: &time)
        try #require(field.string == "ce frumos e. mai frumos ")
        for (place, isOurs) in [(9, false), (23, true)] {
            field.moveCursor(by: place - field.cursor)
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            #expect(board.suggestions.contains { $0.text == "frumso" } == isOurs)
        }
    }

    /// The word before it was changed since: what was typed is still known.
    @Test func aWordIsFoundAfterTheOneBeforeItChanged() throws {
        let (board, field) = start()
        var time = 0.0
        board.type("frumso frmos da ", at: &time)
        try #require(field.string == "frumos frumos da ")
        for (place, typed) in [(6, "frumso"), (13, "frmos")] {
            field.moveCursor(by: place - field.cursor)
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            let choice = try #require(board.suggestions.dropFirst().first)
            #expect(choice.text == typed)
            board.accept(choice)
        }
        #expect(field.string == "frumso frmos da ")
    }

    /// "don’t" with a curly apostrophe and "don't" with a straight one are one word.
    @Test func aContractionIsOfferedOnce() {
        let (board, field) = start()
        board.settings.smartPunctuation = true
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: true))
        var time = 0.0
        board.type("we dont know ", at: &time)
        #expect(field.string == "we don’t know ")
        field.moveCursor(by: 8 - field.cursor)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: true))
        let words = board.suggestions.map(\.text)
        #expect(words.prefix(2) == ["don’t", "dont"] && Set(words).count == words.count, "\(words)")
    }

    /// Where the taps were says nothing once the keys are elsewhere, as when the phone is opened.
    @Test func anOlderWordForgetsItsTapsWhenThePhoneOpens() throws {
        let (board, field) = start(keepsLog: true)
        var time = 0.0
        board.type("a wrod is ", at: &time)
        board.layOut(places[2])
        field.moveCursor(by: 4 - field.cursor)
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        _ = board.takeLog()
        let typed = try #require(board.suggestions.dropFirst().first)
        #expect(typed.text == "wrod")
        board.accept(typed)
        #expect(board.takeLog().outcomes.first?.taps.isEmpty == true)
    }

    /// The mistake is seen two words later: all of it is deleted, by the letter or with delete held, and written again. Once may
    /// have been a whim. From the second time on the word is fixed for you, until you take that back.
    @Test(arguments: [("mwrgem", "mergem", "mergem"), ("acaswe", "acasa", "acasă"), ("zgubix", "zgubic", "zgubic")], [false, true])
    func aMistakeSeenTwoWordsLaterTeaches(_ words: (wrong: String, right: String, written: String), _ holds: Bool) {
        let (board, field) = start(keepsLog: true)
        var time = 0.0
        func sync(corrects: Bool) {
            board.settings.corrects = corrects
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        }
        for lesson in 1...2 {
            board.type("azi ", at: &time)
            let kept = field.string.count
            // As if it was not caught by itself.
            sync(corrects: false)
            board.type("\(words.wrong) la mare ", at: &time)
            #expect(field.string.hasSuffix("\(words.wrong) la mare "), "\(field.string)")
            sync(corrects: true)
            if holds {
                while field.string.count > kept { board.fingers.deleteWord() }
            } else {
                while field.string.count > kept { board.tap("delete", at: &time) }
            }
            #expect(field.string.count == kept && field.string.hasSuffix("azi "))
            board.type("\(words.right) la mare ", at: &time)
            #expect(field.string.hasSuffix("azi \(words.written) la mare "), "\(field.string)")
            #expect(board.engine.corrector!.memory.fix(words.wrong, words.written) == lesson)
        }
        // Whatever comes after it leaves it alone.
        for next in ["și", "nu", "la", "acum", "cu"] {
            board.type("azi \(words.wrong) \(next == "și" ? "si" : next) ", at: &time)
            #expect(field.string.hasSuffix(" \(words.written) \(next) "), "\(field.string.suffix(40))")
        }
        board.type("\(words.wrong) ", at: &time)
        #expect(field.string.hasSuffix(" \(words.written) "), "\(field.string)")
        // One tap on delete, and it is no habit any more.
        board.tap("delete", at: &time)
        #expect(field.string.hasSuffix(" \(words.wrong) "), "\(field.string)")
        board.type("si ", at: &time)
        #expect(board.engine.corrector!.memory.habitualFix(of: words.wrong) == nil)
    }

    /// The same when they tap into the word and change a letter there.
    @Test(arguments: [("mwrgem", "mergem"), ("zgubix", "zgubic")]) func aWordChangedInPlaceTeachesTheSame(_ words: (wrong: String, right: String)) throws {
        let (board, field) = start()
        var time = 0.0
        func sync(corrects: Bool = true) {
            board.settings.corrects = corrects
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        }
        for lesson in 1...2 {
            sync(corrects: false)
            board.type("azi \(words.wrong) la mare ", at: &time)
            sync()
            // Behind the letter that is wrong.
            let (wrong, right) = (Array(words.wrong), Array(words.right))
            let place = try #require(wrong.indices.first { wrong[$0] != right[$0] })
            let end = field.string.count
            field.moveCursor(by: -(" la mare ".count + wrong.count - place - 1))
            sync()
            board.tap("delete", at: &time)
            board.type(String(right[place]), at: &time)
            field.moveCursor(by: end - field.cursor)
            sync()
            #expect(field.string.hasSuffix("azi \(words.right) la mare "), "\(field.string)")
            let memory = try #require(board.engine.corrector).memory
            #expect(memory.fix(words.wrong, words.right) == lesson && memory.count(of: words.wrong) == 0)
        }
        board.type("azi \(words.wrong) ", at: &time)
        #expect(field.string.hasSuffix("azi \(words.right) "), "\(field.string)")
    }

    /// "OFC" is no "ofc", and "Tmrw" in the middle of a sentence may be a name.
    @Test func aHabitLeavesAbbreviationsAndNamesAlone() {
        let corrector = WordTests.lists.corrector()
        corrector.changeMemory { for _ in 0..<2 { $0.recordFix("mwrgem", "mergem", by: 1); $0.recordFix("ofc", "off", by: 1) } }
        func written(_ word: String, after previous: String = "azi") -> String {
            corrector.correction(for: TypedWord(word, previous: previous), context: previous.isEmpty ? "" : previous + " ") ?? word
        }
        #expect(corrector.habit(for: TypedWord("OFC", previous: "azi")) == nil && corrector.habit(for: TypedWord("ofc", previous: "azi")) == "off")
        #expect(corrector.habit(for: TypedWord("Mwrgem", previous: "azi")) == nil)
        #expect(written("mwrgem") == "mergem" && written("Mwrgem", after: "") == "Mergem" && written("MWRGEM") == "MERGEM")
    }

    /// Whoever writes a word that way on purpose at other times is asked for more, and a real word is never replaced.
    @Test func aWordMeantAtOtherTimesIsLeftAlone() {
        var memory = TypingMemory()
        for _ in 0..<2 { memory.recordFix("frt", "frate", by: 1) }
        #expect(memory.habitualFix(of: "frt") == "frate")
        memory.record("frt", after: nil)
        #expect(memory.habitualFix(of: "frt") == nil)
        memory.recordFix("frt", "frate", by: 1)
        #expect(memory.habitualFix(of: "frt") == "frate")
        let corrector = WordTests.lists.corrector()
        for _ in 0..<4 { corrector.recordFix("casa", to: "masa") }
        #expect(corrector.memory.fixes == nil)
        corrector.changeMemory { for _ in 0..<4 { $0.recordFix("casa", "masa", by: 1) } }
        #expect(corrector.correction(for: TypedWord("casa", previous: "o"), context: "o ") != "masa")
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
