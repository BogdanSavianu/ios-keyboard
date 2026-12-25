import Foundation
@testable import KeyboardCore
import KeyboardWords
import Testing

@testable import KeyboardModel

/// Built by Tools/model and not kept in git.
let sentenceModelFile = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../../../../build/model/sentence.model")
let sentenceModel = SentenceModel(url: sentenceModelFile)

/// The sentence model on the real keyboard, only where it was built.
@Suite(.enabled(if: sentenceModel != nil))
struct SentenceModelTests {
    static let lists = WordLists()

    private func board(_ field: Field) -> Board {
        let corrector = Self.lists.corrector()
        corrector.sentence = sentenceModel
        let board = Board(document: field, settings: plain, corrector: corrector)
        board.ranksElsewhere = true
        board.layOut(places[0])
        board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false))
        return board
    }

    /// Typed right, or with only the accents left out, and nothing the model sees later in the sentence breaks it.
    @Test(arguments: [
        ("mai bine ca mine ", "mai bine ca mine "), ("i think that this is fine ", "i think that this is fine "),
        ("the cat sat on a mat ", "the cat sat on a mat "), ("am un meeting la ora cinci ", "am un meeting la ora cinci "),
        ("did he lie to the police ", "did he lie to the police "), ("she said that it was over ", "she said that it was over "),
        ("nu stiu ce sa fac ", "nu știu ce să fac "), ("as vrea sa merg acasa ", "aș vrea să merg acasă "),
        ("cred ca ai dreptate ", "cred că ai dreptate "),
        // Hardly anybody types the apostrophe, and the sentence model took it away again.
        ("you dont have to ", "you don't have to "), ("i cant go today ", "i can't go today "),
        ("it doesnt work at all ", "it doesn't work at all "), ("i didnt know that ", "i didn't know that "),
        ("she isnt here yet ", "she isn't here yet "), ("they wont come with us ", "they won't come with us "),
        ("nu stiu dar i dont care ", "nu știu dar i don't care "),
    ])
    func rightWordsStay(text: String, wanted: String) {
        for before in ["", "Bine. ", "Hai sa vedem! Ok 🙂. "] {
            let field = Field(before)
            var time = 0.0
            board(field).type(text, at: &time)
            #expect(field.string == before + wanted)
        }
    }

    /// The pairs of words alone can't tell these apart.
    @Test(arguments: [
        ("copiii sau dus ", "copiii s-au dus "), ("ei sau dus la mare ", "ei s-au dus la mare "), ("cafea sau dus ", "cafea sau duș "),
        ("trimis sau primit ", "trimis sau primit "), ("mancat sau baut ceva ", "mâncat sau băut ceva "),
    ])
    func theSentenceTellsWhereAHyphenWas(text: String, wanted: String) {
        let field = Field("Bine. ")
        var time = 0.0
        board(field).type(text, at: &time)
        #expect(field.string == "Bine. " + wanted)
    }

    /// Words that are right only with the one after them. Which of these the model is sure enough of changes when it is trained again.
    static let choices = ["as putea ", "were going ", "its not ", "fata ta ", "as vrea ", "tara mea "]

    /// How many words the model changed in each of these after `before`.
    private func revised(after before: String) -> [Int] {
        var time = 0.0
        return Self.choices.map { text in
            let board = board(Field(before))
            board.type(text, at: &time)
            return board.takeLog().tally.revised
        }
    }

    /// It once worked in an empty field only: after another sentence it looked at another place.
    @Test(arguments: ["da. ", "Bine. ", "salut ce faci. ", "Am zis “da”… 🙂 bine! "]) func itWorksAfterAnotherSentence(before: String) {
        let field = Field(before)
        let board = board(field)
        var time = 0.0
        board.type("as vrea sa merg acasa ", at: &time)
        #expect(field.string == before + "aș vrea să merg acasă ")
        #expect(revised(after: before).contains(1))
    }

    /// On another thread after each letter, so that no space waits: the same words, and nothing learned or typed by it.
    @Test(arguments: ["as vrea sa merg acasa si apoi la magazin ", "i think that teh cat is on the mat ", "nu stiu dar i dont care ", "ma duc azi la ei "], [false, true])
    func whatWasWeighedAheadIsTheSame(text: String, onPage: Bool) throws {
        // One of its own: other tests ask the shared one meanwhile.
        let model = try #require(SentenceModel(url: sentenceModelFile))
        func typed(ahead: Bool) throws -> (String, Data, found: Int) {
            let field = Field("Bine. ")
            let board = board(field)
            board.engine.corrector!.sentence = model
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false, isPrivate: onPage))
            var time = 0.0
            model.forget()
            let before = model.foundAhead
            for letter in text {
                board.type(String(letter), at: &time)
                guard ahead, var job = board.suggestionJob() else { continue }
                let (shown, learned) = (field.string, board.engine.corrector!.memory.learnedWords.map(\.key))
                job.run()
                var rereading = job.rereading()
                board.finish(job)
                rereading?.run()
                #expect(field.string == shown && board.engine.corrector!.memory.learnedWords.map(\.key) == learned)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            return (field.string, try encoder.encode(board.engine.corrector!.memory.learnedWords.map(\.key).sorted()), model.foundAhead - before)
        }
        let (alone, ahead) = (try typed(ahead: false), try typed(ahead: true))
        #expect(alone.0 == ahead.0 && alone.1 == ahead.1)
        // Each space but the first word's asks about the word before.
        let asked = text.split(separator: " ").count - 1
        #expect(ahead.found >= asked / 2, "\(ahead.found) of \(asked)")
    }

    /// A download or a copy that was cut short.
    @Test func aCutFileIsNoModel() throws {
        let whole = try Data(
            contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .appendingPathComponent("../../../../build/model/sentence.model"), options: .alwaysMapped)
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        for length in [0, 40, 100, 5000, whole.count / 2, whole.count - 4000, whole.count - 1] {
            try whole.prefix(length).write(to: file)
            #expect(SentenceModel(url: file) == nil, "\(length) of \(whole.count)")
        }
    }

    /// "as" became "aș" once "vrea" followed: one delete takes back that word, and not the next.
    @Test func deleteTakesBackWhatItChose() {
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

    /// The keyboard went away while a sentence was being read: its answer is not kept.
    @Test func whatIsForgottenStaysForgotten() async throws {
        let model = try #require(SentenceModel(url: sentenceModelFile))
        let sentence = "azi as vrea"
        let range = sentence.range(of: "as")!
        let readings = [SentenceModel.Reading(word: "aș", taps: -1, score: -5), .init(word: "as", taps: -1, score: -6)]
        _ = model.weigh(readings, at: range, in: sentence, written: "as")
        #expect(model.answered == 1)
        var left = 0
        for _ in 0..<10 {
            model.forget()
            async let read = Task.detached { model.weigh(readings, at: range, in: sentence, written: "as") }.value
            try await Task.sleep(for: .milliseconds(2))
            model.forget()
            _ = await read
            left += model.answered
        }
        // On a busy Mac the reading may begin after it was told to forget.
        #expect(left < 4)
    }

    /// The keyboard went away while the last letter was being ranked: the sentence is not read any more.
    @Test func nothingIsReadAfterTheKeyboardLeft() throws {
        let model = try #require(SentenceModel(url: sentenceModelFile))
        for leaves in [false, true] {
            let board = board(Field("Bine. "))
            board.engine.corrector!.sentence = model
            board.sync(InputTraits(autocapitalization: .none, smartPunctuation: false, isPrivate: true))
            var time = 0.0
            board.type("as vrea", at: &time)
            var job = try #require(board.suggestionJob())
            if leaves { board.leave() }
            job.run()
            var rereading = try #require(job.rereading())
            rereading.run()
            #expect((model.answered == 0) == leaves)
            model.forget()
        }
    }

    /// For Keyboard health: what it read, changed and had taken back.
    @Test func itsWorkIsCounted() throws {
        let changed = try #require(revised(after: "da. ").firstIndex(of: 1))
        let board = board(Field("da. "))
        var time = 0.0
        board.type(Self.choices[changed], at: &time)
        board.tap("delete", at: &time)
        let done = board.takeLog().tally
        #expect(done.reread == 1 && done.revised == 1 && done.revisedUndone == 1)
        #expect(done.rereadTime > 0)
        #expect(board.takeLog().tally.reread == 0)
        var health = Health()
        health.typed(done)
        health.typed(done)
        #expect(health.rereading?.words == 2 && health.rereading?.changed == 2 && health.rereading?.takenBack == 2)
    }
}
