import Foundation
@testable import KeyboardCore
import Testing

@testable import KeyboardModel

/// A clock that a test sets.
final class Hand: @unchecked Sendable { var time = 0.0 }

/// Apps that do not do what they are told, and what may be learned and offered.
struct TrustTests {
    private func board(_ field: any TextDocument, clock: Hand = Hand(), _ change: (inout Settings) -> Void = { _ in }) -> Board {
        var settings = plain
        change(&settings)
        let board = Board(document: field, settings: settings, corrector: WordTests.lists.corrector(), clock: { clock.time })
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return board
    }

    private func type(_ text: String, on board: Board, _ clock: Hand, every step: Double = 0.15) {
        for letter in text {
            var time = clock.time
            board.tap(letter == " " ? "space" : letter == "\n" ? "return" : String(letter), at: &time)
            clock.time += step
            hear(board)
        }
    }

    /// iOS calls when the app made something else of the text than we did, and we look again a moment after a correction.
    private func hear(_ board: Board) {
        if let field = board.document as? Strict, field.hasNews { board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false)) }
        if board.awaitsApp { board.checkApp() }
    }

    /// Look by look the keys stand elsewhere, and a look can change while a word is written. Each tap moves with its key, so nothing else is read.
    @Test(arguments: [(2.0, 0.0), (0.0, 2.0)], [1, 2, 3, 4] as [UInt64])
    func aWordIsReadTheSameWhenTheKeysMoveUnderIt(margins: (Double, Double), seed: UInt64) {
        let words = """
            play plan pain pair paid port poor pool lake loop look loan pace page palm park part past path plus poem poll post pull push rain real
            road room salt sand soap soul tool wall warm wear carte copil doar drum fapt gara greu lapte lemn luni multe
            noapte oameni parte plin ploaie poate port praf prea prost scump soare spate toate unde vale vara
            """.split { $0 == " " || $0 == "\n" }.map(String.init)
        var random = SplitMix(seed)
        var wrong: [String] = []
        for word in words {
            let place = Int.random(in: 1..<word.count, using: &random)
            let slips = word.map { _ in (Double.random(in: -0.45...0.45, using: &random), Double.random(in: -0.45...0.45, using: &random)) }
            let written = [true, false].map { moves in
                let clock = Hand()
                let field = Field()
                let board = board(field, clock: clock)
                board.spacing = Spacing(margin: moves ? margins.0 : margins.1, gaps: 1)
                for (index, letter) in word.enumerated() {
                    if index == place { board.spacing = Spacing(margin: margins.1, gaps: 1) }
                    let frame = board.frame(String(letter))
                    let (x, y) = (frame.midX + slips[index].0 * frame.width, frame.midY + slips[index].1 * frame.height)
                    board.fingers.land(1, x: x, y: y, at: clock.time)
                    board.fingers.lift(1, x: x, y: y, at: clock.time + 0.05)
                    clock.time += 0.15
                }
                type(" ", on: board, clock)
                return field.string
            }
            if written[0] != written[1] { wrong.append("\(word.prefix(place))|\(word.dropFirst(place)): \(written[0])instead of \(written[1])") }
        }
        #expect(wrong.isEmpty, "\(wrong)")
    }

    // MARK: The app has the last word

    /// The field is full after "as" and refuses the rest, silently. "as" + "tazi" is not "astazi" there.
    @Test(arguments: [0.12, 0.25, 0.6], [true, false])
    func aFullFieldLosesNothing(step: Double, cuts: Bool) {
        let clock = Hand()
        let field = Strict(limit: 19, clock, cuts: cuts)
        let board = board(field, clock: clock)
        type("salut ce mai faci as", on: board, clock, every: step)
        #expect(field.string == "salut ce mai faci a")
        type("tazi ", on: board, clock, every: step)
        #expect(field.string == "salut ce mai faci a")
        board.accept(Suggestion("astăzi", .literal))
        #expect(field.string.hasPrefix("salut ce mai faci"))
    }

    /// The letter that did not fit is refused so late that space comes first: "vreau s" is not "vreau să" yet.
    @Test(arguments: [0.01, 0.15, 0.4])
    func aLetterRefusedJustNowIsNotCorrected(late: Double) {
        let clock = Hand()
        let field = Strict(limit: 7, clock, late: late)
        let board = board(field, clock: clock)
        type("vreau sa ", on: board, clock, every: 0.12)
        clock.time += 1
        hear(board)
        #expect(field.string == "vreau s")
        for _ in 0..<3 {
            var time = clock.time
            board.tap("delete", at: &time)
            clock.time += 0.15
            hear(board)
        }
        clock.time += 1
        hear(board)
        #expect(field.string == "vrea")
    }

    /// Two letters fit and three do not: the app takes the deleting, and then not the word.
    @Test func whatWasTypedComesBackWhenTheAppRefusesTheCorrection() {
        let clock = Hand()
        let field = Strict(limit: 9, clock)
        let board = board(field, clock: clock)
        type("eu nustiu ", on: board, clock)
        clock.time += 0.3
        hear(board)
        #expect(field.string == "eu nustiu")
        // Without the wish to correct it again and again.
        type(" ", on: board, clock)
        clock.time += 0.3
        hear(board)
        #expect(field.string == "eu nustiu")
    }

    /// A message was sent right after a correction: the empty field is left alone.
    @Test func nothingIsPutBackIntoAnEmptyField() {
        let clock = Hand()
        let field = Strict(limit: 100, clock)
        let board = board(field, clock: clock)
        type("nu stiu ", on: board, clock, every: 0.1)
        #expect(board.awaitsApp)
        field.empty()
        clock.time += 0.3
        board.checkApp()
        #expect(field.string.isEmpty)
        #expect(!board.awaitsApp)
    }

    /// The app answers late, and the bar is tapped meanwhile: the word is not doubled, and a letter still held is typed.
    @Test func aRefusedSuggestionDropsNothing() throws {
        let clock = Hand()
        let field = Strict(limit: 6, clock, late: 0.1)
        let board = board(field, clock: clock)
        type("nu stiu", on: board, clock, every: 0.12)
        let word = try #require(board.suggestions.first { $0.text == "știu" })
        clock.time += 0.02
        let frame = board.frame("q")
        board.fingers.land(7, x: frame.midX, y: frame.midY, at: clock.time)
        clock.time += 0.1
        board.accept(word, at: clock.time)
        #expect(field.string == "nu sti")
        #expect(!board.fingers.isIdle)
    }

    /// Return sent the message, and the app has not said yet that the field is empty.
    @Test func deleteAfterSendingWritesNothing() {
        let field = Chat()
        let clock = Hand()
        let board = board(field, clock: clock)
        type("nu stiu\n", on: board, clock, every: 0.12)
        #expect(field.sent == ["nu știu"])
        #expect(field.string.isEmpty)
        var time = clock.time
        board.tap("delete", at: &time)
        #expect(field.string.isEmpty)
        #expect(field.sent == ["nu știu"])
    }

    /// Most apps: everything is taken, and nothing is said about it.
    @Test(arguments: [0.02, 0.12, 0.6])
    func anAppThatTakesEverythingIsCorrected(step: Double) {
        let clock = Hand()
        let field = Strict(limit: 1000, clock, late: 0.4)
        let board = board(field, clock: clock)
        type("nu stiu ce sa fac ", on: board, clock, every: step)
        #expect(field.string == "nu știu ce să fac ")
        #expect(field.reports == 0)
    }

    /// Some apps change the text as it is typed, as a phone number's spaces. Ours is gone then, and theirs counts.
    @Test func anAppThatChangesTheTextIsBelieved() {
        let clock = Hand()
        let field = Strict(limit: 1000, clock)
        let board = board(field, clock: clock)
        type("nu stiu", on: board, clock)
        field.replace(with: "NU STIU")
        clock.time += 0.1
        hear(board)
        type(" ce", on: board, clock)
        #expect(field.string == "NU STIU ce")
    }

    // MARK: Touches

    /// "q" is still down when a word above the keys is tapped: the word takes its place.
    @Test func aLetterStillHeldDoesNotKeepASuggestionAway() throws {
        let field = Field()
        let board = board(field)
        board.ranksElsewhere = true
        var time = 0.0
        board.type("nu st", at: &time)
        var job = try #require(board.suggestionJob())
        job.run()
        board.finish(job)
        let word = try #require(board.suggestions.first { $0.text == "știu" })
        let frame = board.frame("q")
        board.fingers.land(7, x: frame.midX, y: frame.midY, at: time)
        board.accept(word)
        #expect(field.string == "nu știu ")
        board.fingers.lift(7, x: frame.midX, y: frame.midY, at: time + 0.1)
        #expect(field.string == "nu știu ")
    }

    /// The next word begins while the finger is still on the bar.
    @Test func aLetterThatFollowsASuggestionIsTyped() throws {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("nu st", at: &time)
        let word = try #require(board.suggestions.first { $0.text == "știu" })
        let frame = board.frame("c")
        board.fingers.land(7, x: frame.midX, y: frame.midY, at: time + 0.05)
        board.accept(word, at: time)
        board.fingers.lift(7, x: frame.midX, y: frame.midY, at: time + 0.12)
        #expect(field.string == "nu știu c")
    }

    // MARK: What is learned

    /// "teh" was kept on purpose, and it was typed and written over again later.
    @Test func aWordKeptOnPurposeStaysKept() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("teh ", at: &time)
        board.tap("delete", at: &time)
        #expect(field.string == "teh ")
        board.type("dog teh ", at: &time)
        #expect(field.string == "teh dog teh ")
        for _ in 0..<4 { board.tap("delete", at: &time) }
        board.type("then ", at: &time)
        #expect(field.string == "teh dog then ", "\(field.string)")
        #expect(board.engine.corrector!.memory.isKept("teh"))
    }

    /// "sa" became "să", and then something else was wanted.
    @Test func rephrasingDoesNotSpeakAgainstACorrection() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("vreau sa merg ", at: &time)
        #expect(field.string == "vreau să merg ")
        for _ in 0..<8 { board.tap("delete", at: &time) }
        board.type("pot ", at: &time)
        #expect(field.string == "vreau pot ")
        #expect(board.engine.corrector!.memory.fixes == nil)
    }

    /// Delete was only meant to take the space away: "wrod" came back, and was deleted too.
    @Test func aWordThatCameBackAndWasDeletedIsNotKept() {
        let field = Field()
        let board = board(field)
        var time = 0.0
        board.type("teh ", at: &time)
        #expect(field.string == "the ")
        board.tap("delete", at: &time)
        #expect(field.string == "teh ")
        for _ in 0..<4 { board.tap("delete", at: &time) }
        board.type("then ", at: &time)
        #expect(field.string == "then ")
        let memory = board.engine.corrector!.memory
        #expect(!memory.isKept("teh"))
        #expect(memory.fixes == nil, "\(memory.fixes ?? [:])")
        board.type("teh ", at: &time)
        #expect(field.string == "then the ")
    }

    /// A refusal is made up for when the same correction is left alone.
    @Test func aCorrectionThatStaysCountsAgain() {
        let corrector = WordTests.lists.corrector()
        corrector.recordRefusal(of: "să", for: "sa")
        #expect(corrector.memory.fix("sa", "să") == -1)
        corrector.recordKept("să", for: "sa")
        #expect(corrector.memory.fixes == nil)
        corrector.recordKept("să", for: "sa")
        #expect(corrector.memory.fixes == nil)
    }

    /// Codes, cards and phone numbers are typed in chats too.
    @Test func numbersAreNeverKept() throws {
        let field = Field()
        let board = board(field) { $0.keepsLog = true }
        var time = 0.0
        board.type("codul e ", at: &time)
        board.tap("layer", at: &time)
        board.type("482913 ", at: &time)
        board.type("stiu ", at: &time)
        #expect(field.string == "codul e 482913 știu ")
        board.engine.corrector!.changeMemory { _ in }
        let kept = String(decoding: try JSONEncoder().encode(board.engine.corrector!.memory.learnedWords.map(\.key)), as: UTF8.self)
        #expect(!kept.contains("482913"))
        let all = String(decoding: try JSONEncoder().encode(board.engine.corrector!.memory), as: UTF8.self)
        #expect(!all.contains("482913"))
        let log = String(decoding: try JSONEncoder().encode(board.takeLog().outcomes), as: UTF8.self)
        #expect(!log.contains("482913") && log.contains("știu"))
    }

    /// Going back into a number and changing it, and the word after a number.
    @Test func aNumberThatWasEditedIsNotKept() throws {
        let field = Field("suna la 0000482913")
        let board = board(field)
        var time = 0.0
        field.moveCursor(by: -3)
        board.sync(InputTraits(autocapitalization: .none))
        board.tap("delete", at: &time)
        board.tap("layer", at: &time)
        board.type("7", at: &time)
        field.moveCursor(by: 3)
        board.sync(InputTraits(autocapitalization: .none))
        #expect(field.string == "suna la 0000487913")
        board.tap("space", at: &time)
        board.type("maine sau ", at: &time)
        let all = String(decoding: try JSONEncoder().encode(board.engine.corrector!.memory), as: UTF8.self)
        #expect(!all.contains("0000") && all.contains("sau"), "\(all)")
    }

    /// Not even how many words there were.
    @Test func aPrivateFieldIsNotCounted() {
        let field = Field()
        let board = board(field) { $0.keepsLog = true }
        var time = 0.0
        board.type("nu stiu ", at: &time)
        board.sync(InputTraits(autocapitalization: .none, isPrivate: true))
        board.type("ceva secret ", at: &time)
        #expect(board.takeLog().tally.words == 2)
        board.type("si altul ", at: &time)
        #expect(board.takeLog().tally == TypingTally())
        board.sync(InputTraits(autocapitalization: .none))
        board.type("nu ", at: &time)
        #expect(board.takeLog().tally.words == 1)
    }

    /// Between two fields of a page iOS says for a moment that the field is an ordinary one.
    @Test func aWebPageIsCorrectedAndTeachesNothing() throws {
        let field = Field()
        let board = board(field) { $0.keepsLog = true }
        let page = InputTraits(autocapitalization: .none, isPrivate: true)
        let between = InputTraits(autocapitalization: .none)
        func memory() throws -> String {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            return String(decoding: try encoder.encode(board.engine.corrector!.memory), as: UTF8.self)
        }
        let before = try memory()
        var time = 0.0
        for sentence in ["nu stiu blorfa ", "blorfa stiu"] {
            board.sync(page)
            board.type(sentence, at: &time)
            #expect(field.string.contains("știu") || sentence.last != " ")
            field.deleteBackward(.max)
            board.sync(between)
        }
        board.sync(page)
        for _ in 0..<3 { board.type("blorfa ", at: &time) }
        for _ in 0..<7 { board.tap("delete", at: &time) }
        board.type("glorfa ", at: &time)
        field.deleteBackward(.max)
        board.sync(between)
        #expect(try memory() == before)
        #expect(board.takeLog().outcomes.isEmpty)
        board.type("blorfa ", at: &time)
        #expect(try memory() != before)
    }

    // MARK: What is offered

    @Test func rudeWordsAreNotOfferedUnlessUsed() throws {
        let corrector = WordTests.lists.corrector()
        let lexicon = try #require(corrector.lexicon)
        let rude = ["fuck", "shit"].filter { lexicon.isQuiet($0) }
        #expect(!rude.isEmpty)
        for word in rude {
            for length in 1...word.count {
                let typed = TypedWord(String(word.prefix(length)), taps: [], previous: "")
                let offered = corrector.suggestions(for: typed, context: "", correcting: true, guessing: true).dropFirst().map(\.text)
                #expect(!offered.contains { lexicon.isQuiet($0.lowercased()) }, "\(typed.text): \(offered)")
            }
            // Typed as it is, it stays.
            #expect(corrector.correction(for: TypedWord(word, taps: [], previous: "")) == nil)
        }
        for _ in 0..<3 { corrector.record(rude[0], after: nil) }
        let typed = TypedWord(String(rude[0].dropLast()), taps: [], previous: "")
        #expect(corrector.suggestions(for: typed, context: "", correcting: true, guessing: true).map(\.text).contains(rude[0]))
    }

    /// The space bar hit where "c" was meant would join the two.
    @Test func twoPiecesAreNotJoinedIntoARudeWord() throws {
        let lexicon = try #require(WordTests.lists.corrector().lexicon)
        /// What is there after a tap this far into the space bar, and at the end.
        func written(_ corrector: Corrector, depth: Double) -> (tapped: String, text: String) {
            let field = Field()
            let board = Board(document: field, settings: plain, corrector: corrector)
            board.layOut(places[0])
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
            var time = 0.0
            board.type("what the fu", at: &time)
            let (letter, space) = (board.frame("c"), board.frame("space"))
            let (x, y) = (max(letter.midX, space.x + 2), space.y + depth)
            board.fingers.land(1, x: x, y: y, at: time)
            board.fingers.lift(1, x: x, y: y, at: time + 0.05)
            let tapped = field.string
            time += 0.4
            board.type("k ", at: &time)
            return (tapped, field.string)
        }
        func isRude(_ text: String) -> Bool { text.split(separator: " ").contains { lexicon.isQuiet($0.lowercased()) } }
        let own = WordTests.lists.corrector()
        for _ in 0..<5 { own.record("fuck", after: "the") }
        var joined = 0
        for depth in stride(from: 1.0, through: 20, by: 1) {
            let usual = written(WordTests.lists.corrector(), depth: depth)
            // Nearer the letter it is typed, not joined.
            if usual.tapped.hasSuffix(" ") { #expect(!isRude(usual.text), "\(depth): \(usual.text)") }
            let used = written(own, depth: depth)
            if used.tapped.hasSuffix(" "), isRude(used.text) { joined += 1 }
        }
        // Whoever uses it gets it, so these taps do ask for it.
        #expect(joined > 0)
    }

    /// The word after it speaks for the rude one.
    @Test func aRudeWordIsNotWrittenByUs() throws {
        let lexicon = try #require(WordTests.lists.corrector().lexicon)
        for text in ["what the fuk is ", "what the fu k is ", "this is shi t ", "oh shti it is "] {
            let field = Field()
            let board = board(field)
            var time = 0.0
            board.type(text, at: &time)
            #expect(!field.string.split(separator: " ").contains { lexicon.isQuiet($0.lowercased()) }, "\(field.string)")
        }
    }

    /// Off is off: a letter beside the space bar stays a letter.
    @Test func withoutAutocorrectNothingChanges() {
        let field = Field()
        let board = board(field) { $0.corrects = false }
        var time = 0.0
        let text = "winnfirst casanmea nustiu teh sa "
        board.type(text, at: &time)
        #expect(field.string == text)
    }
}

private typealias Words = [String]
extension [String]: Forgetting {
    public mutating func forget(_ part: String) { removeAll { $0 == part } }
}

/// What the app deletes is gone, wherever it lies.
struct ForgettingTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var shared: URL { folder.appending(path: "shared") }
    private var own: URL { folder.appending(path: "own") }

    @Test func whatWasForgottenDoesNotComeBackFromTheOtherFolder() {
        defer { try? FileManager.default.removeItem(at: folder) }
        // Typed before Full Access was on.
        KeptFile<Words>("a", shared: nil, own: own).write(.init(["one"]))
        let file = KeptFile<Words>("a", shared: shared, own: own)
        // The app can delete only what is shared, and counts up.
        KeptFile<Words>("a", shared: shared, own: nil).delete()
        #expect(file.read(after: 1) == nil)
        file.write(.init(clears: 1, ["two"]))
        #expect(file.read(after: 1) == ["two"])
        #expect(!FileManager.default.fileExists(atPath: own.appending(path: "a").path))
        #expect(file.read(after: 2) == nil)
        file.deleteOld(before: 2)
        #expect(file.written == nil)
    }

    /// Full Access was on, and is off now: the app sees an old copy, and deletes a word there.
    @Test func deletingAWordLeavesWhatWasLearnedSince() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (open, app) = (KeptFile<Words>("a", shared: shared, own: own), KeptFile<Words>("a", shared: shared, own: nil))
        let closed = KeptFile<Words>("a", shared: nil, own: own)
        open.write(.init(["one", "two"]))
        var copy = try #require(open.copy())
        copy.value.append("three")
        closed.write(copy)
        #expect(app.delete(["one"]) == ["two"])

        // The keyboard has more in its hands than in any file.
        var known = try #require(closed.copy())
        known.value.append("four")
        let found = try #require(open.copy())
        #expect(!found.isNewer(than: known))
        #expect(known.obey(found) == ["one"])
        #expect(known.value == ["two", "three", "four"])
        #expect(open.read() == ["two", "three"])

        // "one" is learned again, and the old request does not take it away a second time.
        known.value.append("one")
        closed.write(known)
        #expect(open.read() == ["two", "three", "four", "one"])
        open.write(try #require(open.copy()))
        #expect(app.read() == ["two", "three", "four", "one"])
        #expect(app.delete(["one"]) == ["two", "three", "four"])
        #expect(open.read() == ["two", "three", "four"])
    }

    /// What the app writes is never taken for something learned.
    @Test func onlyTheKeyboardCountsUp() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = KeptFile<Words>("a", shared: shared, own: own)
        file.write(.init(["one"]))
        let known = try #require(file.copy())
        for word in ["one", "two", "three"] { _ = file.delete([word]) }
        #expect(try !#require(file.copy()).isNewer(than: known))
        file.write(known)
        #expect(try #require(file.copy()).isNewer(than: known))
    }

    @Test func aDeletedWordIsForgotten() {
        var memory = TypingMemory()
        for _ in 0..<3 { memory.record("brânzoaicele", after: nil, earlier: nil) }
        memory.keep("teh")
        memory.recordFix("sa", "să", by: -1)
        memory.forget(TypingMemory.word("brânzoaicele"))
        memory.forget(TypingMemory.word("teh"))
        memory.forget(TypingMemory.fixes(of: "sa"))
        #expect(memory.count(of: "brânzoaicele") == 0)
        #expect(!memory.isKept("teh"))
        #expect(memory.fix("sa", "să") == 0)
    }

    @Test func aClearIsAlwaysLater() {
        #expect(Settings.nextClear(after: 0) > 1_700_000_000)
        let next = Settings.nextClear(after: .max - 5)
        #expect(next == .max - 4)
    }

    @Test func nothingLearnedGoesIntoABackup() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = KeptFile<Words>("a", shared: shared, own: own)
        for word in ["one", "two"] { file.write(.init([word])) }
        #expect(try shared.appending(path: "a").resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }
}

/// An app that takes only so many letters. As iOS does, it shows our own edits at once, and a moment later what the app made of
/// them; it calls only when that is something else (measured in the iOS 27.3 simulator: 20 to 35 ms).
private final class Strict: TextDocument {
    private let limit: Int
    private let clock: Hand
    private let late: Double
    private let cuts: Bool
    private var text = ""
    private var shown = ""
    private var due = Double.infinity
    private(set) var reports = 0

    /// - Parameter cuts: what is too long is cut, instead of refused as a whole.
    init(limit: Int, _ clock: Hand, late: Double = 0.025, cuts: Bool = false) {
        (self.limit, self.clock, self.late, self.cuts) = (limit, clock, late, cuts)
    }

    var string: String { text }
    var textBeforeInput: String? {
        settle()
        return shown
    }
    var textAfterInput: String? { "" }
    /// Whether iOS would call now.
    var hasNews: Bool {
        settle()
        defer { isNew = false }
        return isNew
    }

    private var isNew = false
    private func settle() {
        guard clock.time >= due else { return }
        due = .infinity
        guard shown != text else { return }
        isNew = true
        reports += 1
        shown = text
    }

    private func edit(_ change: (inout String) -> Void) {
        settle()
        change(&shown)
        due = min(due, clock.time + late)
    }

    func insert(_ value: String) {
        edit { $0 += value }
        if cuts { text = String((text + value).prefix(limit)) } else if text.count + value.count <= limit { text += value }
    }

    func deleteBackward(_ count: Int) {
        edit { $0.removeLast(min(count, $0.count)) }
        text.removeLast(min(count, text.count))
    }

    func moveCursor(by offset: Int) {}

    func empty() { replace(with: "") }
    func replace(with other: String) {
        text = other
        due = clock.time
    }
}

/// Return sends what was written and empties the field.
private final class Chat: TextDocument {
    private let field = Field()
    private(set) var sent: [String] = []
    var string: String { field.string }
    var textBeforeInput: String? { field.textBeforeInput }
    var textAfterInput: String? { field.textAfterInput }
    func insert(_ text: String) {
        guard text == "\n" else { return field.insert(text) }
        sent.append(field.string)
        field.deleteBackward(field.text.count)
    }
    func deleteBackward(_ count: Int) { field.deleteBackward(count) }
    func moveCursor(by offset: Int) { field.moveCursor(by: offset) }
}

/// What saving costs, every 20 seconds of typing, once years were learned and the log is full.
struct SavingTests {
    @Test func savingIsQuick() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let words = WordTests.lists.pairs
        var random = SplitMix(1)
        var memory = TypingMemory()
        var last = ("", "")
        var slowest = Duration.zero
        for _ in 0..<60_000 {
            // Common words come first in no list, so a power of a random number stands for how often they come.
            let word = words.spelling(Int(pow(Double.random(in: 0..<1, using: &random), 3) * Double(min(words.words, 40_000)))).lowercased()
            let time = ContinuousClock().measure { memory.record(word, after: last.1, earlier: last.0) }
            slowest = max(slowest, time)
            last = (last.1, word)
        }
        var log = CorrectionLog()
        let taps = "propozitie".map { Tap(x: 123.456789, y: 45.678901, key: String($0)) }
        log.add(
            (0..<CorrectionLog.capacity).map { Outcome(.corrected, typed: "propozitie\($0)", became: "propoziție\($0)", before: "această", taps: taps) },
            tally: TypingTally(), keys: "folded-letters")
        func measure(_ name: String, _ work: () -> Void) {
            let time = ContinuousClock().measure(work)
            print("MEASURED saving \(name): \(time.formatted(.units(allowed: [.milliseconds]))) on the Mac")
        }
        print("MEASURED learning a word, the slowest of 60,000: \(slowest.formatted(.units(allowed: [.milliseconds])))")
        // A word learned while the last ones are being written has to copy them.
        measure("making room") { memory.makeRoom() }
        let writing = memory
        measure("one more word meanwhile") { memory.record("propoziție", after: "această", earlier: nil) }
        #expect(writing.total == memory.total - 1)
        let (learned, kept) = (KeptFile<TypingMemory>("learned", shared: folder, own: nil), KeptFile<CorrectionLog>("log", shared: folder, own: nil))
        measure("\(memory.counts.count) words") { learned.write(.init(memory)) }
        measure("a full log") { kept.write(.init(log)) }
        measure("reading a full log") { _ = kept.read() }
        for name in ["learned", "log"] {
            let size = try #require(try FileManager.default.attributesOfItem(atPath: folder.appending(path: name).path)[.size] as? Int)
            print("MEASURED \(name) file: \(size / 1000) KB")
        }
        #expect(kept.read()?.entries.count == CorrectionLog.capacity)
    }
}
