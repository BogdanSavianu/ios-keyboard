import Foundation

struct Score {
    var meant = 0
    var wrong = 0
    /// Words that were on the keys as they were hit, and those of them that came out as something else.
    var typedRight = 0
    var broken = 0
    var capitals = 0
    /// Casual text, where nobody knows what was meant: words that came out as another, not only with accents, an apostrophe or a capital.
    var changed: Int?
    /// Each mistake, how often, and the sentence it came out in once.
    var mistakes: [String: (times: Int, text: String)] = [:]
    /// The suggestions: words they had before a letter was typed, after one, two and three, and the letters they would have saved.
    var offered = [0, 0, 0, 0]
    var lettersMeant = 0
    var lettersSaved = 0
    var key: [Double] = []
    var space: [Double] = []
    /// Where words were lost, by what had happened to them on the keys: how often, and an example.
    var lost: [String: (times: Int, text: String)] = [:]

    static func words(_ text: some StringProtocol) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map { (word) -> String in
            var word = Substring(word)
            while let first = word.first, !first.isLetter, !first.isNumber { word.removeFirst() }
            while let last = word.last, !last.isLetter, !last.isNumber { word.removeLast() }
            return String(word.map { $0 == "’" ? "'" : $0 })
        }.filter { !$0.isEmpty }
    }

    static func plain(_ word: String) -> String { String(word.lowercased().map { Typist.plain[$0] ?? $0 }) }

    /// Counts a finished text against what was meant, lined up word by word. `hit` is each word before it was corrected, if that is known.
    mutating func add(_ text: String, meant: [String], hit: [String]?, isExact: Bool) {
        let out = Self.words(text)
        self.meant += meant.count
        for (want, got) in Self.lineUp(meant, out) {
            guard let want else {
                wrong += 1
                mistakes["+ \(got ?? "")", default: (0, text)].times += 1
                continue
            }
            let isRight = got?.lowercased() == meant[want].lowercased()
            let wasRight = hit?.count == meant.count && hit?[want].lowercased() == meant[want].lowercased()
            if !isRight {
                wrong += 1
                mistakes["\(meant[want]) → \(got ?? "")\(wasRight ? " (was right)" : "")", default: (0, text)].times += 1
            } else if isExact, got != meant[want] {
                capitals += 1
                mistakes["\(meant[want]) → \(got ?? "") (capital)", default: (0, text)].times += 1
            }
            guard wasRight else { continue }
            typedRight += 1
            if !isRight { broken += 1 }
        }
    }

    /// Counts what we changed in a text that was typed exactly as somebody once wrote it.
    mutating func add(_ text: String, asWritten words: [String]) {
        meant += words.count
        func letters(_ word: String) -> String { Self.plain(word).filter { $0.isLetter } }
        for (want, got) in Self.lineUp(words, Self.words(text)) {
            guard let want, letters(words[want]) != got.map(letters) else { continue }
            changed = (changed ?? 0) + 1
            mistakes["\(words[want]) → \(got ?? "")", default: (0, text)].times += 1
        }
        changed = changed ?? 0
    }

    mutating func add(_ other: Score) {
        meant += other.meant
        wrong += other.wrong
        typedRight += other.typedRight
        broken += other.broken
        capitals += other.capitals
        if let more = other.changed { changed = (changed ?? 0) + more }
        mistakes.merge(other.mistakes) { ($0.times + $1.times, $0.text) }
        for at in offered.indices { offered[at] += other.offered[at] }
        lettersMeant += other.lettersMeant
        lettersSaved += other.lettersSaved
        key += other.key
        space += other.space
        lost.merge(other.lost) { ($0.times + $1.times, $0.text) }
    }

    /// Counts a finished text against what was meant, where accents don't count: casual text has hardly any.
    mutating func add(plain text: String, meant: [String]) {
        self.meant += meant.count
        for (want, got) in Self.lineUp(meant.map(Self.plain), Self.words(text).map(Self.plain)) where want.map({ Self.plain(meant[$0]) }) != got {
            wrong += 1
            mistakes["\(want.map { meant[$0] } ?? "+") → \(got ?? "")", default: (0, text)].times += 1
        }
    }

    /// Pairs on a cheapest way from one to the other: a word that is missing has nothing beside it, and one too many no meaning.
    static func lineUp(_ meant: [String], _ out: [String]) -> [(Int?, String?)] {
        let (a, b) = (meant.map { $0.lowercased() }, out.map { $0.lowercased() })
        var cost = [[Int]](repeating: [Int](repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { cost[i][0] = i }
        for j in 0...b.count { cost[0][j] = j }
        for i in 0..<a.count {
            for j in 0..<b.count {
                cost[i + 1][j + 1] = min(cost[i][j + 1] + 1, cost[i + 1][j] + 1, cost[i][j] + (a[i] == b[j] ? 0 : 1))
            }
        }
        var pairs: [(Int?, String?)] = []
        var (i, j) = (a.count, b.count)
        while i > 0 || j > 0 {
            if i > 0, j > 0, cost[i][j] == cost[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1) {
                (i, j) = (i - 1, j - 1)
                pairs.append((i, out[j]))
            } else if i > 0, cost[i][j] == cost[i - 1][j] + 1 {
                i -= 1
                pairs.append((i, nil))
            } else {
                j -= 1
                pairs.append((nil, out[j]))
            }
        }
        return pairs.reversed()
    }

    func line(_ name: String) -> String {
        func share(_ part: Int, _ whole: Int) -> Double { Double(part) / Double(max(whole, 1)) }
        func most(_ times: [Double]) -> Double { times.isEmpty ? 0 : times.sorted()[times.count * 95 / 100] * 1000 }
        if lettersMeant > 0 {
            return String(
                format: "%@ %6d words  offered %.1f %% before a letter, %.1f after one, %.1f after two, %.1f after three  letters saved %.1f %%  ranking %.2f ms",
                name.padding(toLength: 22, withPad: " ", startingAt: 0), meant, 100 * share(offered[0], meant),
                100 * share(offered[1], meant), 100 * share(offered[2], meant), 100 * share(offered[3], meant),
                100 * share(lettersSaved, lettersMeant), most(key))
        }
        if let changed {
            return String(
                format: "%@ %6d words  changed into another word %5.2f in 1,000 (%d)", name.padding(toLength: 22, withPad: " ", startingAt: 0),
                meant, 1000 * share(changed, meant), changed)
        }
        // For a crooked thumb nobody wrote down which words were right before.
        let kept = typedRight == 0 ? "" : String(
            format: "  broken %5.2f in 1,000  capitals %5.2f in 1,000", 1000 * share(broken, typedRight), 1000 * share(capitals, meant))
        return String(
            format: "%@ %6d words  right %6.2f %%%@  key %.2f ms  space %.2f ms",
            name.padding(toLength: 22, withPad: " ", startingAt: 0), meant, 100 - 100 * share(wrong, meant), kept, most(key), most(space))
    }
}
