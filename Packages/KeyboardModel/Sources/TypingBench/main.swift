import Foundation
@testable import KeyboardCore
@testable import KeyboardModel
import KeyboardWords

/// Types sentences on the keyboard and counts the words that come out wrong. Tools/bench [tune|report] [sentences] [suites]
/// Suites that begin with `real` type with taps of real people, and slips as often as they happen. Other
/// taps are simulated, except for `google` and `vertanen`: people's own, on their own phones, moved onto our keys.
/// `Tools/bench try "text"` types one text and says what each word was weighed against.
/// Only the half for tuning shows its mistakes. The other half is for reporting and stays unseen.
let arguments = CommandLine.arguments.dropFirst()
let half = arguments.contains("report") ? "report" : "tune"
let count = arguments.compactMap { Int($0) }.first ?? 800
/// `why` says for each word that came out wrong which stage lost it. Only on the half for tuning.
let explains = arguments.contains("why") && half == "tune"
let folder = ProcessInfo.processInfo.environment["WORDS"] ?? "build/words"
let lists = WordLists()
// To try other numbers: TUNE="missing=-4.5,reach=4"
for part in (ProcessInfo.processInfo.environment["TUNE"] ?? "").split(separator: ",") {
    let (name, value) = (String(part.split(separator: "=")[0]), Double(part.split(separator: "=")[1])!)
    switch name {
    case "missing": Corrector.tuning.slips.missing = value
    case "extra": Corrector.tuning.slips.extra = value
    case "swapped": Corrector.tuning.slips.swapped = value
    case "digit": KeyMap.digitOdds.first = value
    case "digitInside": KeyMap.digitOdds.inside = value
    case "leastLetter": KeyMap.leastLetter = value
    case "deleteOdds": KeyMap.edgeOdds.delete = value
    case "shiftOdds": KeyMap.edgeOdds.shift = value
    case "shiftFirst": KeyMap.edgeOdds.shiftFirst = value
    case "toolEdge": Board.toolEdge.typing = value
    default:
        precondition(Corrector.tuning.values[name] != nil, name)
        Corrector.tuning.values[name] = value
    }
}
let width = ProcessInfo.processInfo.environment["WIDTH"].flatMap(Double.init) ?? 452.0

struct Sentence {
    var text: String
    /// For each word its taps, and the one on the space bar after it if there was one. Somebody who went back has more than letters.
    var taps: [(letters: [(x: Double, y: Double)], space: (x: Double, y: Double)?)] = []
    var person = ""
    /// What somebody really typed for it, slips and all, when that is known (`aalto`).
    var typed: String?
}

func lines(_ name: String) -> [String] {
    // The files are made by Tools/words. Without them there is nothing to measure.
    try! String(contentsOfFile: "\(folder)/\(name)", encoding: .utf8).split(separator: "\n").map(String.init)
}

func sentences(_ language: String) -> [Sentence] { lines("\(language)-\(half).txt").prefix(count).map { Sentence(text: $0) } }

/// Sentences people typed on their phones with autocorrect off, as they left them (Tools/words/aalto.py). Each letter typed is
/// tapped in the middle of its key: a slip reads as a sure tap on the wrong key, which is harder to undo than a real one.
func aalto() -> [Sentence] {
    lines("aalto-\(half).txt").prefix(count).map {
        let parts = $0.split(separator: "\t").map(String.init)
        return Sentence(text: parts[0], typed: parts[1])
    }
}

/// Numbers of one to four digits after a short word, for the row of them above the letters (`ROWS=numbers`).
func numbers() -> [Sentence] {
    var random = Random(state: 7)
    return (0..<count).map { place in
        Sentence(text: ["la", "at", "ora", "in"][place % 4] + " " + String(Int.random(in: 1..<[10, 100, 1000, 10000][place % 4], using: &random)))
    }
}

/// Only those with an apostrophe or a hyphen in a word.
func contracted(_ sentences: [Sentence]) -> [Sentence] {
    sentences.filter { $0.text.contains("'") || $0.text.contains(/\p{L}-\p{L}/) }
}

/// The first half of a Romanian sentence and the second of an English one, or the other way round.
func mixed() -> [Sentence] {
    zip(sentences("ro"), sentences("en")).enumerated().map { place, pair in
        let (one, two) = place.isMultiple(of: 2) ? (pair.0, pair.1) : (pair.1, pair.0)
        let (head, tail) = (one.text.split(separator: " "), two.text.split(separator: " "))
        return Sentence(text: (head.prefix((head.count + 1) / 2) + tail.suffix((tail.count + 1) / 2)).joined(separator: " "))
    }
}

func people(_ source: String) -> [Sentence] {
    lines("taps.txt").map { $0.split(separator: "\t").map(String.init) }.filter { $0[0] == source && $0[1] == half }.map { line in
        func place(_ tap: Substring) -> (x: Double, y: Double) {
            let at = tap.split(separator: ",").compactMap { Double($0) }
            return (at[0], at[1])
        }
        let words = line[4].split(separator: "|", omittingEmptySubsequences: false).map { word in
            let parts = word.split(separator: "/", omittingEmptySubsequences: false)
            return (letters: parts[0].split(separator: " ").map(place), space: parts.count > 1 ? place(parts[1]) : nil)
        }
        return Sentence(text: line[3], taps: words, person: line[2])
    }
}

/// Real people of this half, by how they tap. Those who hit another key with more than 6 % of their taps typed without looking.
let persons: [Person] = {
    var places: [Character: (x: Double, y: Double)] = [:]
    for (row, keys) in [(0.0, "qwertyuiop"), (0.5, "asdfghjkl"), (1.5, "zxcvbnm")].enumerated() {
        for (column, key) in keys.1.enumerated() { places[key] = (Double(column) + keys.0, Double(row)) }
    }
    func hit(_ at: (x: Double, y: Double)) -> Character {
        func away(_ key: (x: Double, y: Double)) -> Double { pow(key.x - at.x, 2) + pow((key.y - at.y) * 1.25, 2) }
        return places.min { away($0.value) < away($1.value) }!.key
    }
    return (people("google") + people("vertanen")).chunked { $0.person == $1.person }.compactMap { sentences in
        var person = Person(misses: [], spaces: [], wrong: 0)
        for sentence in sentences {
            for (word, taps) in zip(sentence.text.lowercased().split(separator: " "), sentence.taps) {
                if let space = taps.space { person.spaces.append(space) }
                guard word.count == taps.letters.count, word.allSatisfy({ places[$0] != nil }) else { continue }
                for (letter, tap) in zip(word, taps.letters) {
                    person.misses.append((tap.x - places[letter]!.x, tap.y - places[letter]!.y))
                    if hit(tap) != letter { person.wrong += 1 }
                }
            }
        }
        person.wrong /= Double(max(person.misses.count, 1))
        return person.misses.count > 200 && person.spaces.count > 30 && (0.02...0.06).contains(person.wrong) ? person : nil
    }
}()

struct Suite {
    var name: String
    var sentences: () -> [Sentence]
    var holds = false
    var isCrooked = false
    /// Keeps what it learned from one sentence to the next, as the keyboard will.
    var learns = false
    var corrects = true
    /// Corrected by Apple's spell checker for this language instead of by us.
    var apple: String?
    /// Sentences as somebody wrote them, slips too: only what we change is counted.
    var isCasual = false
    /// Looks at the suggestions after every letter.
    var suggests = false
    /// One space in eight is not hit at all.
    var missesSpaces = false
    /// One word in eight has a letter that was not hit, hit twice, or swapped with the next.
    var slips = false
    /// Real people's taps, with letters missing and too many as often as people do that (`Person`).
    var isReal = false
    /// "dont" for "don't" and "nam" for "n-am", as many people type.
    var isBare = false
}

let suites = [
    Suite(name: "en exact") { sentences("en") },
    Suite(name: "ro held", sentences: { sentences("ro") }, holds: true),
    Suite(name: "learning ro held", sentences: { sentences("ro") }, holds: true, learns: true),
    Suite(name: "learning ro bare", sentences: { sentences("ro") }, learns: true),
    Suite(name: "learning en exact", sentences: { sentences("en") }, learns: true),
    Suite(name: "learning mixed held", sentences: mixed, holds: true, learns: true),
    Suite(name: "ro bare") { sentences("ro") },
    Suite(name: "mixed held", sentences: mixed, holds: true),
    Suite(name: "mixed bare", sentences: mixed),
    Suite(name: "en thumbs alone", sentences: { sentences("en") }, isCrooked: true, corrects: false),
    Suite(name: "en thumbs", sentences: { sentences("en") }, isCrooked: true),
    Suite(name: "en thumbs learning", sentences: { sentences("en") }, isCrooked: true, learns: true),
    Suite(name: "ro thumbs", sentences: { sentences("ro") }, isCrooked: true),
    Suite(name: "ro thumbs learning", sentences: { sentences("ro") }, isCrooked: true, learns: true),
    Suite(name: "held ro thumbs learning", sentences: { sentences("ro") }, holds: true, isCrooked: true, learns: true),
    Suite(name: "mixed thumbs learning", sentences: mixed, isCrooked: true, learns: true),
    Suite(name: "ro spaces missed", sentences: { sentences("ro") }, learns: true, missesSpaces: true),
    Suite(name: "en spaces missed", sentences: { sentences("en") }, learns: true, missesSpaces: true),
    Suite(name: "ro slips", sentences: { sentences("ro") }, learns: true, slips: true),
    Suite(name: "en slips", sentences: { sentences("en") }, learns: true, slips: true),
    Suite(name: "real ro", sentences: { sentences("ro") }, learns: true, isReal: true),
    Suite(name: "real en", sentences: { sentences("en") }, learns: true, isReal: true),
    Suite(name: "real mixed", sentences: mixed, learns: true, isReal: true),
    Suite(name: "bare exact ro", sentences: { contracted(sentences("ro")) }, holds: true, isBare: true),
    Suite(name: "bare real en", sentences: { contracted(sentences("en")) }, learns: true, isReal: true, isBare: true),
    Suite(name: "bare real ro", sentences: { contracted(sentences("ro")) }, learns: true, isReal: true, isBare: true),
    Suite(name: "bare real mixed", sentences: { contracted(mixed()) }, learns: true, isReal: true, isBare: true),
    Suite(name: "real casual ro", sentences: { sentences("ro-casual") }, learns: true, isCasual: true, isReal: true),
    Suite(name: "real casual en", sentences: { sentences("en-casual") }, learns: true, isCasual: true, isReal: true),
    Suite(name: "aalto typed", sentences: aalto),
    Suite(name: "aalto alone", sentences: aalto, corrects: false),
    Suite(name: "apple aalto", sentences: aalto, corrects: false, apple: "en"),
    Suite(name: "real numbers", sentences: numbers, isReal: true),
    Suite(name: "alone real ro", sentences: { sentences("ro") }, corrects: false, isReal: true),
    Suite(name: "alone real en", sentences: { sentences("en") }, corrects: false, isReal: true),
    Suite(name: "casual ro", sentences: { sentences("ro-casual") }, learns: true, isCasual: true),
    Suite(name: "casual en", sentences: { sentences("en-casual") }, learns: true, isCasual: true),
    Suite(name: "suggest en", sentences: { sentences("en") }, learns: true, suggests: true),
    Suite(name: "suggest ro", sentences: { sentences("ro") }, learns: true, suggests: true),
    Suite(name: "google alone", sentences: { people("google") }, corrects: false),
    Suite(name: "google learning", sentences: { people("google") }, learns: true),
    Suite(name: "vertanen alone", sentences: { people("vertanen") }, corrects: false),
    Suite(name: "vertanen learning", sentences: { people("vertanen") }, learns: true),
    Suite(name: "apple en exact", sentences: { sentences("en") }, corrects: false, apple: "en"),
    Suite(name: "apple ro held", sentences: { sentences("ro") }, holds: true, corrects: false, apple: "ro"),
    Suite(name: "apple ro bare", sentences: { sentences("ro") }, corrects: false, apple: "ro"),
    Suite(name: "apple en thumbs", sentences: { sentences("en") }, isCrooked: true, corrects: false, apple: "en"),
    Suite(name: "apple ro thumbs", sentences: { sentences("ro") }, holds: true, isCrooked: true, corrects: false, apple: "ro"),
    Suite(name: "apple ro spaces missed", sentences: { sentences("ro") }, corrects: false, apple: "ro", missesSpaces: true),
    Suite(name: "apple en spaces missed", sentences: { sentences("en") }, corrects: false, apple: "en", missesSpaces: true),
    Suite(name: "apple ro slips", sentences: { sentences("ro") }, corrects: false, apple: "ro", slips: true),
    Suite(name: "apple en slips", sentences: { sentences("en") }, corrects: false, apple: "en", slips: true),
    Suite(name: "apple real ro", sentences: { sentences("ro") }, corrects: false, apple: "ro", isReal: true),
    Suite(name: "apple real en", sentences: { sentences("en") }, corrects: false, apple: "en", isReal: true),
    Suite(name: "apple google", sentences: { people("google") }, corrects: false, apple: "en"),
    Suite(name: "apple vertanen", sentences: { people("vertanen") }, corrects: false, apple: "en"),
]

/// Types words one letter at a time and looks each time whether the word is offered.
func suggest(_ words: [String], typist: inout Typist, score: inout Score) {
    let clock = ContinuousClock()
    for word in words {
        score.meant += 1
        score.lettersMeant += word.count + 1
        var saved: Int?
        for typed in 0...word.count {
            if typed > 0 { typist.type(word[word.index(word.startIndex, offsetBy: typed - 1)]) }
            guard typed < 4 || saved == nil else { continue }
            let start = clock.now
            guard var job = typist.board.suggestionJob() else { continue }
            job.run()
            typist.board.finish(job)
            score.key.append((clock.now - start) / .seconds(1))
            let isOffered = typist.board.engine.suggestions.contains { $0.kind != .literal && $0.text.lowercased() == word.lowercased() }
            if isOffered, saved == nil {
                saved = word.count - typed
                if typed < 4 { for at in typed..<4 { score.offered[at] += 1 } }
            }
        }
        // Picking one is a tap, and types the space too.
        score.lettersSaved += saved ?? 0
        typist.type(" ")
    }
}

/// The sentence with a slip in one word of eight.
func slipped(_ text: String, _ random: inout Random) -> String {
    text.split(separator: " ", omittingEmptySubsequences: false).map { word in
        var letters = Array(word)
        let places = letters.indices.filter { letters[$0].isLetter }
        guard random.next() % 8 == 0, places.count > 1 else { return String(word) }
        let at = places[Int(random.next() % UInt64(places.count))]
        switch random.next() % 3 {
        case 0: letters.remove(at: at)
        case 1: letters.insert(letters[at], at: at)
        default:
            guard at + 1 < letters.count, letters[at + 1].isLetter else { return String(word) }
            letters.swapAt(at, at + 1)
        }
        return String(letters)
    }.joined(separator: " ")
}

/// What the keys made of a word: "right", or how many letters were wrong, missing and too many on a shortest way back.
func slip(_ typed: String, _ meant: String) -> String {
    let (a, b) = (Array(typed), Array(meant))
    typealias Way = (wrong: Int, missing: Int, extra: Int)
    func cost(_ way: Way) -> Int { way.wrong + way.missing + way.extra }
    var row: [Way] = (0...b.count).map { (0, $0, 0) }
    for (i, letter) in a.enumerated() {
        var next: [Way] = [(0, 0, i + 1)]
        for (j, other) in b.enumerated() {
            let ways: [Way] = [
                (row[j].wrong + (letter == other ? 0 : 1), row[j].missing, row[j].extra),
                (next[j].wrong, next[j].missing + 1, next[j].extra), (row[j + 1].wrong, row[j + 1].missing, row[j + 1].extra + 1),
            ]
            next.append(ways.min { cost($0) < cost($1) }!)
        }
        row = next
    }
    let way = row[b.count]
    if cost(way) == 0 { return "right" }
    return cost(way) > 2 ? "3 or more" : [(way.wrong, "wrong"), (way.missing, "missing"), (way.extra, "extra")].filter { $0.0 > 0 }
        .map { "\($0.0) \($0.1)" }.joined(separator: ", ")
}

/// Says why a word did not come out as meant: not found, not the likeliest, or held back.
func reason(_ meant: String, _ typist: Typist, _ corrector: Corrector) -> (() -> (why: String, note: String))? {
    let before = typist.field.string
    let word = Words.current(in: before)
    let taps = typist.board.engine.typing.letters
    guard !word.isEmpty, taps.count == word.count else { return nil }
    let typed = TypedWord(String(word), taps: taps, previous: Words.previous(before: word, in: before))
    let context = String(before[..<word.startIndex])
    let ranked = corrector.inContext(corrector.ranked(typed), typed, context: context, lists.lexicon).filter { !$0.isCompletion }
    let kind = slip(String(word).lowercased(), Score.plain(meant))
    return {
        let place = ranked.firstIndex { $0.word.lowercased() == meant.lowercased() }
        let isWord = lists.lexicon.isWord(meant.lowercased())
        let why = place == nil ? (isWord ? "not found" : "not a word we know") : place == 0 ? "held back" : "ranked lower"
        let note = ranked.prefix(3).map { String(format: "%@ %.1f+%.1f", $0.word, $0.logLikelihood, $0.logPosterior - $0.logLikelihood) }
        return (kind + ": " + why, "\(meant) \(word) [\(note.joined(separator: ", "))]" + (place.map { String(format: " it %.1f+%.1f", ranked[$0].logLikelihood, ranked[$0].logPosterior - ranked[$0].logLikelihood) } ?? ""))
    }
}

/// One person's sentences, in order.
func type(_ sentences: ArraySlice<Sentence>, _ suite: Suite, seed: UInt64) -> Score {
    var score = Score()
    let clock = ContinuousClock()
    let corrector = suite.corrects ? lists.corrector() : nil
    // To look again with the sentence model: SENTENCE=build/model/sentence.model. One per run, as the phone has one.
    if let path = ProcessInfo.processInfo.environment["SENTENCE"] {
        corrector?.sentence = SentenceModel(url: URL(fileURLWithPath: path))
    }
    let person = suite.isReal ? persons[Int(seed) % persons.count] : nil
    let thumbs = suite.isCrooked || suite.isReal ? Thumbs(person: person, random: Random(state: seed)) : nil
    var typist = Typist(corrector, width: width, thumbs: thumbs, holds: suite.holds)
    typist.board.ranksElsewhere = true
    var misses = Random(state: seed)
    for sentence in sentences {
        // Most sentences come after another one. In an empty field the sentence model once worked, and nowhere else.
        let opening = "Bine. "
        typist.clear(after: opening)
        var written: String { String(typist.field.string.dropFirst(opening.count)) }
        if !suite.learns { corrector?.changeMemory { $0 = TypingMemory() } }
        let words = Score.words(sentence.text)
        if suite.suggests {
            suggest(words, typist: &typist, score: &score)
            continue
        }
        if sentence.taps.isEmpty {
            var text = suite.slips ? slipped(sentence.text, &misses) : sentence.typed ?? sentence.text
            if suite.isBare { text.removeAll { $0 == "'" || $0 == "-" } }
            var at = 0
            // Each word as it stood on the screen when it was finished.
            var (shown, word) = ([String](), "")
            for (place, character) in (text + " ").enumerated() {
                if suite.isReal, !character.isLetter, character != "'", character != "-" {
                    if word.isEmpty { word = String(Words.current(in: typist.field.string)) }
                    if character == " " { (shown, word) = (shown + (word.isEmpty ? [] : [word]), "") }
                }
                var why: (() -> (why: String, note: String))?
                if explains, suite.isReal, character == " ", at < words.count, let corrector { why = reason(words[at], typist, corrector) }
                defer {
                    if character == " " {
                        let came = Words.current(in: String(typist.field.string.dropLast()))
                        if let why, came.lowercased() != words[at].lowercased() {
                            let (why, note) = why()
                            score.lost[why, default: (0, note)].times += 1
                            if ProcessInfo.processInfo.environment["WHY"] == why { print("   ", note, "→", came) }
                        }
                        at += 1
                    }
                }
                if suite.missesSpaces, character == " ", place < text.count, misses.next() % 8 == 0 { continue }
                let start = clock.now
                typist.type(character)
                let took = (clock.now - start) / .seconds(1)
                if character == " " { score.space.append(took) } else { score.key.append(took) }
            }
            if suite.isReal, !suite.isCasual, sentence.typed == nil, suite.apple == nil {
                score.add(written, meant: words, hit: shown, isExact: false)
                continue
            }
        } else {
            for word in sentence.taps {
                for tap in word.letters { typist.tap(person: tap, isSpace: false) }
                if let space = word.space { typist.tap(person: space, isSpace: true) } else { typist.type(" ") }
            }
        }
        if suite.isCasual, suite.isReal {
            score.add(plain: written, meant: words)
            continue
        }
        if suite.isCasual {
            score.add(written, asWritten: words)
            continue
        }
        if let typed = sentence.typed {
            let text = suite.apple.map { Apple.corrected(written, language: $0) } ?? written
            score.add(text, meant: words, hit: Score.words(typed), isExact: false)
            continue
        }
        let hit = suite.isCrooked || suite.isReal || suite.missesSpaces || suite.slips || !sentence.taps.isEmpty ? nil : suite.holds ? words : words.map(Score.plain)
        let text = suite.apple.map { Apple.corrected(written, language: $0) } ?? written
        score.add(text, meant: words, hit: hit, isExact: hit != nil)
    }
    return score
}

if arguments.first == "try" {
    let corrector = lists.corrector()
    corrector.sentence = ProcessInfo.processInfo.environment["SENTENCE"].flatMap { SentenceModel(url: URL(fileURLWithPath: $0)) }
    for text in arguments.dropFirst() {
        var typist = Typist(corrector, width: width, holds: arguments.contains("held"))
        for character in text + " " {
            if character == " " {
                let before = typist.field.string
                let word = Words.current(in: before)
                let typed = TypedWord(String(word), taps: [], previous: Words.previous(before: word, in: before))
                let context = String(before[..<word.startIndex])
                let shares = (corrector.expected(after: context) as? WordPairs.Next)?.shares ?? []
                print(before, shares.map { String(format: "%.2f", $0) })
                if let split = corrector.missedSpaces(typed, context: context) {
                    print(String(format: "    split into \"%@\", odds %.1f of %.1f", split.words, split.odds, Corrector.splitLogOdds))
                }
                for candidate in corrector.inContext(corrector.ranked(typed), typed, context: context, lists.lexicon).prefix(8) {
                    let word = candidate.word
                    print(
                        String(
                            format: "    %@ taps %.1f words %.1f accents %.1f = %.1f%@", word, candidate.logLikelihood,
                            candidate.logPosterior - candidate.logLikelihood - candidate.accents, candidate.accents,
                            candidate.logPosterior, candidate.isLiteral ? " typed" : candidate.isCompletion ? " unfinished" : ""))
                }
            }
            typist.type(character)
        }
        print("=", typist.field.string)
    }
    exit(0)
}

if arguments.first == "digits" {
    Digits.run()
    exit(0)
}

if arguments.first == "habits" {
    Habits.run(Array(arguments.dropFirst()))
    exit(0)
}

if arguments.first == "taps" {
    Taps.run(Array(arguments.dropFirst()))
    exit(0)
}

// Tools/bench sentence-check FILE: the Swift reading of the sentence model beside Tools/model/reference.py's.
if arguments.first == "sentence-check" {
    SentenceCheck.run(Array(arguments.dropFirst()))
    exit(0)
}

if arguments.first == "emit" {
    Emit.run(Array(arguments.dropFirst()))
    exit(0)
}

// Tools/bench next "text": what is offered after it, before any letter.
if arguments.first == "next" {
    for text in arguments.dropFirst() {
        let typist = Typist(lists.corrector(), width: width)
        typist.field.insert(text)
        typist.board.sync(InputTraits(autocapitalization: .sentences))
        if var job = typist.board.suggestionJob() {
            job.run()
            typist.board.finish(job)
        }
        let next = lists.corrector().expected(after: text)
        print("\(text) →", typist.board.suggestions.map(\.text), next?.likeliest(8, startingWith: "") ?? [])
    }
    exit(0)
}

let chosen = arguments.filter { Int($0) == nil && !["tune", "report", "why", "quiet"].contains($0) }
for suite in suites where chosen.isEmpty || chosen.contains(where: { suite.name.hasPrefix($0) }) {
    let start = ContinuousClock().now
    let all = suite.sentences()
    var parts: [ArraySlice<Sentence>] = []
    if all.first?.person.isEmpty == false {
        parts = all.chunked { $0.person == $1.person }
    } else {
        parts = stride(from: 0, to: all.count, by: 100).map { all[$0..<min($0 + 100, all.count)] }
    }
    nonisolated(unsafe) var scores = [Score?](repeating: nil, count: parts.count)
    let lock = NSLock()
    let people = parts
    DispatchQueue.concurrentPerform(iterations: people.count) { place in
        let score = type(people[place], suite, seed: UInt64(place) + 7)
        lock.withLock { scores[place] = score }
    }
    var total = Score()
    for score in scores { total.add(score!) }
    print(total.line(suite.name), String(format: " (%.0f s)", (ContinuousClock().now - start) / .seconds(1)))
    if explains {
        for (why, lost) in total.lost.sorted(by: { $0.value.times > $1.value.times }).prefix(30) {
            print("    \(lost.times)  \(why)".padding(toLength: 44, withPad: " ", startingAt: 0), lost.text)
        }
    } else if half == "tune", !chosen.isEmpty, !arguments.contains("quiet") {
        for (mistake, times) in total.mistakes.sorted(by: { ($1.value.times, $0.key) < ($0.value.times, $1.key) }).sorted(by: { $0.key.hasSuffix("(was right)") && !$1.key.hasSuffix("(was right)") }).prefix(80) {
            print("    \(times.times)  \(mistake)".padding(toLength: 44, withPad: " ", startingAt: 0), times.text)
        }
    }
}

extension Array {
    func chunked(by belongs: (Element, Element) -> Bool) -> [ArraySlice<Element>] {
        var parts: [ArraySlice<Element>] = []
        var from = startIndex
        for at in indices.dropFirst() where !belongs(self[at - 1], self[at]) {
            parts.append(self[from..<at])
            from = at
        }
        if from < endIndex { parts.append(self[from...]) }
        return parts
    }
}
