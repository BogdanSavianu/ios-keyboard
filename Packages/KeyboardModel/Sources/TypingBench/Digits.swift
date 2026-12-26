import Foundation
@testable import KeyboardCore
@testable import KeyboardModel

/// Digits under real people's taps, with the row of numbers: how many came out where a letter was meant, how high on their key, what became
/// of those words, and how whole numbers came out. `ROWS=numbers Tools/bench digits [report] [sentences]`
enum Digits {
    struct Count {
        var letters = 0, slips: [(v: Double, meant: Character, came: String)] = []
        var words: [(meant: String, typed: String, came: String)] = []
        var codes: [(meant: String, typed: String, came: String)] = []
        var digits = 0, hits: [Double] = [], numbers: [(meant: String, typed: String, came: String)] = []

        mutating func add(_ other: Count) {
            letters += other.letters
            slips += other.slips
            words += other.words
            digits += other.digits
            codes += other.codes
            hits += other.hits
            numbers += other.numbers
        }
    }

    /// A digit that was meant, inside a word or at its end. None of them were used to choose the numbers in `lettersForDigit`.
    private static let codes = ["am un mp3", "despre covid19", "e b2b", "are ps5", "un s24", "the h2o", "is v2", "la et3", "ios27", "un i7", "ip4", "the a4", "stau la ap1a", "bloc bl4b",
        "cu gpt4o", "la et3b", "un mp3ul", "scara sc2a", "the rtx4ti", "un a320neo"]

    static func run() {
        let texts = ["ro", "en", "ro-casual", "en-casual"].flatMap { sentences($0).prefix(count).map(\.text) } + numbers().map(\.text)
            + (0..<count).map { codes[$0 % codes.count] }
        let parts = stride(from: 0, to: texts.count, by: 100).map { Array(texts[$0..<min($0 + 100, texts.count)]) }
        nonisolated(unsafe) var counts = [Count?](repeating: nil, count: parts.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: parts.count) { place in
            let count = type(parts[place], seed: UInt64(place) + 7)
            lock.withLock { counts[place] = count }
        }
        var all = Count()
        for count in counts { all.add(count!) }
        func high(_ all: [Double]) -> String {
            [(-9.0, -0.25), (-0.25, 0), (0, 0.25), (0.25, 9)].map { low, top in String(format: "%.0f %%", 100 * Double(all.count { $0 >= low && $0 < top }) / Double(max(all.count, 1))) }
                .joined(separator: " / ")
        }
        print("letters", all.letters, "came out as digits", all.slips.count, "how high (top quarter / over the middle / under it / bottom quarter)", high(all.slips.map(\.v)))
        let right = all.words.count { $0.meant.lowercased() == $0.came.lowercased() }
        print("words with a digit", all.words.count, "right after the space", right)
        for word in all.words.prefix(half == "tune" ? 60 : 0) { print("   ", word.meant, word.typed, "→", word.came) }
        print("digits meant", all.digits, "hit", all.hits.count, "how high", high(all.hits))
        print("codes", all.codes.count, "right", all.codes.count { $0.meant == $0.came }, "typed right", all.codes.count { $0.meant == $0.typed })
        print("numbers", all.numbers.count, "right", all.numbers.count { $0.meant == $0.came })
        for word in all.numbers.filter({ $0.meant != $0.came }).prefix(half == "tune" ? 40 : 0) { print("   ", word.meant, word.typed, "→", word.came) }
    }

    private static func type(_ texts: [String], seed: UInt64) -> Count {
        var count = Count()
        let thumbs = Thumbs(person: persons[Int(seed) % persons.count], random: Random(state: seed))
        var typist = Typist(lists.corrector(), width: width, thumbs: thumbs)
        typist.board.ranksElsewhere = true
        for text in texts {
            typist.clear(after: "Bine. ")
            var meant = ""
            for character in text + " " {
                let typed = String(Words.current(in: typist.field.string))
                let before = typist.board.engine.typing.letters.count
                typist.type(character)
                guard character != " " else {
                    let came = String(Words.current(in: String(typist.field.string.dropLast())))
                    if meant.allSatisfy(\.isNumber), !meant.isEmpty { count.numbers.append((meant, typed, came)) }
                    else if meant.contains(where: \.isNumber) { count.codes.append((meant, typed, came)) }
                    else if typed.contains(where: \.isNumber) { count.words.append((meant, typed, came)) }
                    meant = ""
                    continue
                }
                meant.append(character)
                let taps = typist.board.engine.typing.letters
                guard taps.count > before, let tap = taps.last, let frame = typist.board.grid.frame(of: tap.key) else { continue }
                let (_, v) = TouchModel.offset(x: tap.x, y: tap.y, in: typist.board.grid.cell(of: frame))
                if character.isLetter {
                    count.letters += 1
                    if tap.key.first?.isNumber == true { count.slips.append((v, character, tap.key)) }
                } else if character.isNumber {
                    count.digits += 1
                    if tap.key == String(character) { count.hits.append(v) }
                }
            }
        }
        return count
    }
}
