import Foundation
@testable import KeyboardCore

/// What the sentence model learns from: sentences typed with real people's taps (`Person`), and for each word what was meant, what
/// came out, what the keys typed, and what else it could have been, each with how well the taps fit it and its score in context.
///
///     Tools/bench emit FILE FIRST COUNT [held] [bare] [joined]      one line a sentence, on standard output
///
/// With `bare`, apostrophes are left out in three sentences of four, as people do. With `joined`, hyphens inside words are, in all of
/// them, and "s-au" is one word: TUNE="sentenceHyphens=1" has it among the readings of "sau".
///
/// A line: the sentence meant, the one that came out, the letters the keys typed, then for each word its readings,
/// `word,taps,score;word,taps,score`, with tabs between. Sentences whose words don't line up (a word lost to a missing tap)
/// are left out. Only the people of the half for tuning type.
enum Emit {
    static let readings = 8

    static func words(_ text: String, joined: Bool = false) -> [String] {
        let characters = Array(text)
        var ranges: [Range<Int>] = []
        for range in Words.ranges(in: characters) {
            if joined, let last = ranges.last, range.lowerBound == last.upperBound + 1, characters[last.upperBound] == "-" {
                ranges[ranges.count - 1] = last.lowerBound..<range.upperBound
            } else {
                ranges.append(range)
            }
        }
        return ranges.map { String(characters[$0]) }
    }

    static func run(_ arguments: [String]) {
        let (file, first, count) = (arguments[0], Int(arguments[1])!, Int(arguments[2])!)
        let (holds, isBare, isJoined) = (arguments.contains("held"), arguments.contains("bare"), arguments.contains("joined"))
        let all = try! String(contentsOfFile: file, encoding: .utf8).split(separator: "\n").dropFirst(first).prefix(count).map(String.init)
        let parts = stride(from: 0, to: all.count, by: 100).map { Array(all[$0..<min($0 + 100, all.count)]) }
        nonisolated(unsafe) var out = [[String]](repeating: [], count: parts.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: parts.count) { place in
            let seed = UInt64(first / 100 + place)
            let lines = emit(parts[place], seed: seed, holds: holds || seed % 10 < 3, isBare: isBare, isJoined: isJoined)
            lock.withLock { out[place] = lines }
        }
        for lines in out {
            for line in lines { print(line) }
        }
    }

    static func emit(_ sentences: [String], seed: UInt64, holds: Bool, isBare: Bool = false, isJoined: Bool = false) -> [String] {
        let corrector = lists.corrector()
        let person = persons[Int(seed) % persons.count]
        var typist = Typist(corrector, width: width, thumbs: Thumbs(person: person, random: Random(state: seed)), holds: holds)
        typist.board.ranksElsewhere = true
        var lines: [String] = []
        for (place, sentence) in sentences.enumerated() {
            typist.clear()
            var taken: [(typed: String, readings: String)] = []
            var previous: Character?
            let characters = Array(sentence + " ")
            for (at, character) in characters.enumerated() {
                if isJoined, character == "-", at > 0, characters[at - 1].isLetter, characters[at + 1].isLetter { continue }
                if let previous, Words.isWordCharacter(previous), !Words.isWordCharacter(character) {
                    taken.append(take(typist, corrector))
                }
                if character != "'" || !isBare || place % 4 == 0 { typist.type(character) }
                previous = character
            }
            let meant = words(sentence, joined: isJoined)
            let came = words(typist.field.string, joined: isJoined)
            // A tap on return or a sign that took the line apart.
            guard !typist.field.string.contains(where: \.isNewline), !taken.contains(where: { $0.typed.contains("\t") }),
                meant.count == came.count, meant.count == taken.count, taken.allSatisfy({ words($0.typed).count == 1 })
            else { continue }
            lines.append(
                ([sentence, typist.field.string.trimmingCharacters(in: .whitespaces), taken.map(\.typed).joined(separator: " ")]
                    + taken.map(\.readings)).joined(separator: "\t"))
        }
        return lines
    }

    /// The word before the caret, just before what ends it is typed.
    static func take(_ typist: Typist, _ corrector: Corrector) -> (typed: String, readings: String) {
        let before = typist.field.string
        let word = Words.current(in: before)
        let taps = typist.board.engine.typing.letters
        guard !word.isEmpty, taps.count == word.count else { return (String(word), "") }
        let typed = TypedWord(String(word), taps: taps, previous: Words.previous(before: word, in: before))
        let context = String(before[..<word.startIndex])
        let readings = corrector.readings(of: typed, after: context).map { String(format: "%@,%.2f,%.2f", $0.word, $0.taps, $0.score) }
        return (String(word), readings.joined(separator: ";"))
    }
}
