import Foundation
@testable import KeyboardCore
import KeyboardWords

/// How fast the keyboard picks up somebody's own words. A week of sentences, 500 words a day, with each of these words said about once
/// a day: is it left alone, offered from its first letters, and written where one of its letters hit the key beside it?
/// Simulated: the sentences are from the half for tuning, taps are on the middle of the keys.
///
///     Tools/bench habits [word …]
enum Habits {
    static let words = [
        "pt", "dc", "npc", "vb", "ms", "bn", "cv", "nush", "mno", "sal", "pls", "btw", "idk", "omg", "tmrw", "ngl", "brb", "sapt", "tel",
        "bro", "haha", "acm", "cf", "nr", "mult", "scz", "ofc", "rn", "lmk", "wdym",
    ]
    static let perDay = 500
    static let around = [("am zis", "bine"), ("eu cred", "da"), ("azi", "mergem"), ("vezi", "ca vine"), ("stai", "ca vin acum")]

    /// The word with one letter on the key to its right, or to its left at the end of a row, at each place.
    static func slips(_ word: String) -> [String] {
        let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"].map(Array.init)
        return word.indices.map { at in
            var letters = word
            for row in rows {
                guard let place = row.firstIndex(of: word[at]) else { continue }
                letters.replaceSubrange(at...at, with: String(row[place + 1 < row.count ? place + 1 : place - 1]))
            }
            return letters
        }
    }

    static func run(_ chosen: [String]) {
        let words = chosen.isEmpty ? Self.words : chosen
        let corrector = lists.corrector()
        var days = zip(lines("ro-tune.txt"), lines("en-tune.txt")).flatMap { [$0, $0, $1] }.map { $0.split(separator: " ").map(String.init) }[...]
        var random = Random(state: 3)
        func write(_ text: String) -> (text: String, bar: [String]) {
            let own = lists.corrector()
            own.changeMemory { $0 = corrector.memory }
            var typist = Typist(own, width: width)
            typist.clear(after: "Bine. ")
            for character in text { typist.type(character) }
            return (typist.field.string, typist.board.suggestions.map(\.text))
        }
        // Sentences that are no part of the week. Do the words learned in it get in the way of others?
        let others = Array(days.suffix(300))
        days = days.dropLast(300)
        func ordinary() -> (wrong: Int, words: Int) {
            let own = lists.corrector()
            var typist = Typist(own, width: width)
            typist.board.ranksElsewhere = true
            var (wrong, words) = (0, 0)
            for sentence in others.map({ $0.joined(separator: " ") }) {
                own.changeMemory { $0 = corrector.memory }
                typist.clear(after: "Bine. ")
                for character in sentence + " " { typist.type(character) }
                let (meant, came) = (Score.words(sentence), Score.words(String(typist.field.string.dropFirst(6))))
                wrong += zip(meant, came).count { $0.lowercased() != $1.lowercased() } + abs(meant.count - came.count)
                words += meant.count
            }
            return (wrong, words)
        }
        for day in 0...7 {
            if day > 0 {
                var said = 0
                var left = words.shuffled(using: &random)
                while said < perDay, var sentence = days.popFirst() {
                    if said * words.count > (words.count - left.count) * perDay, let word = left.popLast() {
                        sentence.insert(word, at: Int.random(in: 0...sentence.count, using: &random))
                    }
                    said += sentence.count
                    var (before, earlier): (String?, String?) = ("", nil)
                    for word in sentence {
                        let word = word.trimmingCharacters(in: .punctuationCharacters)
                        guard !word.isEmpty else { continue }
                        corrector.record(word, after: before, earlier: earlier)
                        (before, earlier) = (word, before)
                    }
                }
            }
            guard [0, 1, 3, 7].contains(day) else { continue }
            let results = words.enumerated().map { place, word in
                let (before, after) = around[place % around.count]
                let alone = write("\(before) \(word) \(after) ").text.contains(" \(word) ")
                let offered = write("\(before) \(word.dropLast())").bar.contains(word)
                let slips = slips(word).map { ($0, write("\(before) \($0) \(after) ").text.dropFirst(7 + before.count).split(separator: " ").first.map(String.init) ?? "") }
                if !chosen.isEmpty { print("  day \(day)", word, alone ? "left alone" : "changed", offered ? "offered" : "not offered", slips.map { "\($0.0) → \($0.1)" }) }
                return (alone, offered, slips.count { $0.1 == word }, slips.count { $0.1 != word && $0.1 != $0.0 }, slips.count)
            }
            if day == 0 || day == 7 {
                let (wrong, words) = ordinary()
                print("day \(day): of \(words) other words, typed without accents and slips, \(wrong) came out wrong")
            }
            let all = results.reduce(0) { $0 + $1.4 }
            print(
                "day \(day): left alone \(results.count { $0.0 }) of \(words.count), offered \(results.count { $0.1 }),",
                "slips fixed \(results.reduce(0) { $0 + $1.2 }) of \(all), made another word \(results.reduce(0) { $0 + $1.3 })")
        }
        // Somebody who has typed for a year: every word of theirs that nobody else writes is looked through when one more is learned.
        for at in 0..<18_000 { corrector.record("zq" + String(at, radix: 26).map { String(UnicodeScalar(97 + Int(String($0), radix: 26)!)!) }.joined(), after: nil, earlier: nil) }
        let clock = ContinuousClock()
        var times: [Double] = []
        for at in 0..<20 {
            corrector.record(words[at % words.count], after: nil, earlier: nil)
            let first = clock.measure { _ = corrector.ranked(TypedWord("cevs", taps: [], previous: nil)) }
            times.append(first / .milliseconds(1))
        }
        times.sort()
        print("with 18,000 words of one's own, the first ranking after a word is learned: half under \(times[10]) ms, most \(times[19]) ms")
    }
}
