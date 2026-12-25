import Foundation
@testable import KeyboardCore
import KeyboardModel
import KeyboardWords

/// Do the borders between the keys go to where somebody taps, and do they get more words right for it?
/// Everybody types the same sentences twice: once as the keyboard is, and once without learning where the taps land. Words are learned
/// both times. After 1,000 words the grip changes to its mirror image. Simulated, on the half for tuning. `google` and `vertanen` are
/// people's own taps, in their order, where no grip is changed by us.
///
///     Tools/bench taps [crooked] [own way] [straight] [google] [vertanen]
enum Taps {
    /// How many taps the drawn keys read as the letter that was meant, and how many the borders as they were just then.
    struct Hits {
        var taps = 0
        var drawn = 0
        var learned = 0
    }

    struct Block {
        var score = Score()
        var hits = Hits()
    }

    static let ends = [100, 500, 1000, 1020, 1050, 1100, 1500]
    static let turned = 1000

    /// Everybody misses in a way of their own: each key a bit to one side, all of them low.
    static func thumbs(_ kind: String, _ seed: UInt64) -> Thumbs {
        var random = Random(state: seed)
        var thumbs = Thumbs(random: Random(state: seed + 100))
        switch kind {
        case "straight": (thumbs.drift, thumbs.others) = ([:], (0, 0))
        case "own way":
            thumbs.others = (random.gaussian() * 0.12, 0.1 + random.gaussian() * 0.12)
            thumbs.drift = Dictionary(uniqueKeysWithValues: "abcdefghijklmnopqrstuvwxyz".map {
                ($0, (thumbs.others.x + random.gaussian() * 0.12, thumbs.others.y + random.gaussian() * 0.12))
            })
        default: break
        }
        return thumbs
    }

    static func type(_ sentences: ArraySlice<Sentence>, _ kind: String, seed: UInt64, learns: Bool) -> [Block] {
        let corrector = lists.corrector()
        var typist = Typist(corrector, width: width, thumbs: sentences.first?.taps.isEmpty == true ? thumbs(kind, seed) : nil)
        typist.board.ranksElsewhere = true
        var blocks = ends.map { _ in Block() }
        var words = 0
        for sentence in sentences {
            guard let at = ends.firstIndex(where: { words < $0 }) else { break }
            if words >= turned, ends[at] == 1020, blocks[at].score.meant == 0 { typist.thumbs?.turn() }
            typist.clear(after: "Bine. ")
            typist.hits = Hits()
            if !learns { corrector.changeMemory { $0.touches = TouchModel() } }
            let meant = Score.words(sentence.text)
            if sentence.taps.isEmpty { for character in sentence.text + " " { typist.type(character) } }
            for (word, taps) in zip(meant, sentence.taps) {
                let letters: [Character?] = word.count == taps.letters.count ? word.lowercased().map { $0 } : taps.letters.map { _ in nil }
                for (tap, letter) in zip(taps.letters, letters) { typist.tap(person: tap, isSpace: false, meant: letter) }
                if let space = taps.space { typist.tap(person: space, isSpace: true, meant: " ") } else { typist.type(" ") }
            }
            blocks[at].score.add(String(typist.field.string.dropFirst(6)), meant: meant, hit: nil, isExact: false)
            blocks[at].hits.taps += typist.hits.taps
            blocks[at].hits.drawn += typist.hits.drawn
            blocks[at].hits.learned += typist.hits.learned
            words += meant.count
        }
        return blocks
    }

    static func run(_ chosen: [String]) {
        let simulated = ["crooked", "own way", "straight"]
        for kind in chosen.isEmpty ? simulated + ["google", "vertanen"] : chosen {
            let parts: [ArraySlice<Sentence>]
            if simulated.contains(kind) {
                let sentences = zip(lines("ro-tune.txt"), lines("en-tune.txt")).flatMap { [$0, $0, $1] }.map { Sentence(text: $0) }
                parts = (0..<8).map { sentences[($0 * 400)..<(($0 + 1) * 400)] }
            } else {
                parts = TypingBench.people(kind).chunked { $0.person == $1.person }
            }
            let (people, sentences) = (parts.count, parts)
            print("\(kind), \(people) people")
            nonisolated(unsafe) var sums: [Bool: [Block]] = [:]
            let lock = NSLock()
            DispatchQueue.concurrentPerform(iterations: people * 2) { place in
                let (person, learns) = (place / 2, place.isMultiple(of: 2))
                let blocks = type(sentences[person], kind, seed: UInt64(person) + 7, learns: learns)
                lock.withLock {
                    guard var sum = sums[learns] else { return sums[learns] = blocks }
                    for at in sum.indices {
                        sum[at].score.add(blocks[at].score)
                        sum[at].hits.taps += blocks[at].hits.taps
                        sum[at].hits.drawn += blocks[at].hits.drawn
                        sum[at].hits.learned += blocks[at].hits.learned
                    }
                    sums[learns] = sum
                }
            }
            func share(_ part: Int, _ whole: Int) -> Double { 100 * Double(part) / Double(max(whole, 1)) }
            for (at, end) in ends.enumerated() where sums[true]![at].score.meant > 0 {
                let (with, without) = (sums[true]![at], sums[false]![at])
                print(
                    String(
                        format: "  to word %4d%@: taps on the right key %.1f %% drawn, %.1f %% without learning, %.1f %% with; words right %.1f %% without, %.1f %% with (%d)",
                        end, end > turned && simulated.contains(kind) ? " (new grip)" : "", share(with.hits.drawn, with.hits.taps), share(without.hits.learned, without.hits.taps),
                        share(with.hits.learned, with.hits.taps), 100 - share(without.score.wrong, without.score.meant),
                        100 - share(with.score.wrong, with.score.meant), with.score.meant))
            }
        }
    }
}

extension Thumbs {
    /// The other hand, or the phone held from the other side.
    mutating func turn() {
        drift = drift.mapValues { (-$0.x, $0.y - 0.15) }
        others = (-others.x, others.y - 0.15)
    }
}
