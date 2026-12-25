/// Ours, not iikb's. What usually follows what, in two languages at once, from `Tools/words/build.py`.
///
/// Each language has its own likelihood for every word, and for a word before, the likelihoods of what follows it more often than
/// elsewhere. How much each language counts for the next word comes from the words before it: they are read one by one, each
/// more likely in one language than in the other, and a writer changes language now and then.
///
/// Layout, little-endian: `KWP2`, the numbers of words, of the lexicon's nodes, of words that also come before with a hyphen
/// ("s-"), and of languages; then u32s: how many words end before each 64th node, each ending node's word, each word's node, and
/// the hyphened words. Words are numbered in alphabetical order, so those that start alike are side by side. Then for each
/// language: where each word before begins in the list that follows (words, hyphened words, a sentence's start), the list
/// (word × 256 + likelihood), every word's own likelihood, and what each word before leaves to all others.
/// At the end, how often each word has a hyphen after it, in 255ths, and how likely each letter is after two others in any word, letter by letter, one place more for a word's start and end.
/// Likelihoods are `-ln p` in tenths, 0 for never; what is left to others in fiftieths.
public final class WordPairs: Sendable {
    let lexicon: Lexicon
    private let bytes: Bytes
    let words: Int
    private let hyphened: Int
    private let ranks: Int
    private let orders: Int
    private let nodes: Int
    private let hyphens: Int
    private let tables: [Table]
    private let letters: Int
    private let links: Int
    private let places: Int

    fileprivate struct Table {
        var starts: Int
        var list: Int
        var alone: Int
        var rests: Int
    }

    public init?(bytes: Bytes, lexicon: Lexicon) {
        guard bytes.count >= 20, Array(bytes[0..<4]) == Array("KWP2".utf8) else { return nil }
        self.bytes = bytes
        self.lexicon = lexicon
        func u32(_ at: Int) -> Int { Self.u32(bytes, at) }
        words = u32(4)
        let nodeCount = u32(8)
        hyphened = u32(12)
        guard nodeCount == lexicon.nodeCount else { return nil }
        ranks = 20
        orders = ranks + (nodeCount + 63) / 64 * 4
        nodes = orders + words * 4
        hyphens = nodes + words * 4
        var tables: [Table] = []
        var at = hyphens + hyphened * 4
        for _ in 0..<u32(16) {
            let before = words + hyphened + 1
            let list = at + (before + 1) * 4
            guard list <= bytes.count else { return nil }
            let alone = list + u32(list - 4) * 4
            tables.append(Table(starts: at, list: list, alone: alone, rests: alone + words))
            at = (alone + words + before + 3) / 4 * 4
        }
        links = at
        letters = at + words
        places = lexicon.letters.count + 1
        guard (letters + places * places * places + 3) / 4 * 4 == bytes.count else { return nil }
        self.tables = tables
    }

    private static func u32(_ bytes: Bytes, _ at: Int) -> Int {
        Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
    }

    private func u32(_ at: Int) -> Int { Self.u32(bytes, at) }

    /// ln P(spelling) of a word that isn't in the lexicon: a name looks like other words, a slip mostly doesn't.
    func spelled(_ word: String) -> Double {
        let end = places - 1
        var (one, two, total) = (end, end, 0.0)
        for letter in word.lowercased().map({ lexicon.index(of: $0).map(Int.init) }) + [end] {
            guard let letter else {
                total -= 6
                continue
            }
            total -= Double(bytes[letters + (one * places + two) * places + letter]) / 10
            (one, two) = (two, letter)
        }
        return total
    }

    /// A word's number, for one of the lexicon's.
    func number(of word: some StringProtocol) -> Int? {
        guard let node = lexicon.node(for: word), lexicon.logWord(node) != nil else { return nil }
        return number(at: node)
    }

    private func number(at node: Lexicon.Node) -> Int {
        var rank = u32(ranks + node.index / 64 * 4)
        for index in (node.index / 64 * 64)..<node.index where lexicon.logWord(Lexicon.Node(index, at: lexicon.nodes)) != nil {
            rank += 1
        }
        return u32(orders + rank * 4)
    }

    /// The numbers of the words that start with `prefix`.
    private func range(startingWith prefix: String) -> Range<Int> {
        guard !prefix.isEmpty else { return 0..<words }
        guard let start = lexicon.node(for: prefix) else { return 0..<0 }
        var first = start
        while lexicon.logWord(first) == nil {
            guard let child = lexicon.children(first).first(where: { _ in true }) else { return 0..<0 }
            first = child
        }
        var last = start
        while let child = lexicon.children(last).reduce(nil, { $1 as Lexicon.Node? ?? $0 }) { last = child }
        return number(at: first)..<(number(at: last) + 1)
    }

    /// The word with this number, as the lexicon spells it.
    func spelling(_ number: Int) -> String {
        lexicon.spelling(at: Lexicon.Node(u32(nodes + number * 4), at: lexicon.nodes))
    }

    /// Where a word stands among the words before: "s", "s-", or "" for a sentence's start.
    private func place(_ word: String) -> Int? {
        if word.isEmpty { return words + hyphened }
        guard word.last == "-" else { return number(of: word) }
        guard let number = number(of: word.dropLast()) else { return nil }
        var (low, high) = (0, hyphened)
        while low < high {
            let middle = (low + high) / 2
            if u32(hyphens + middle * 4) < number { low = middle + 1 } else { high = middle }
        }
        return low < hyphened && u32(hyphens + low * 4) == number ? words + low : nil
    }

    private static let tenths: [Double] = (0..<256).map { $0 == 0 ? 0 : Math.exp(-Double($0) / 10) }

    /// A word before in one language: its part of the list, and what it leaves to words that aren't in it.
    fileprivate struct Before {
        var list: Range<Int>
        var rest: Double
    }

    private func before(_ place: Int?, in table: Table) -> Before {
        guard let place else { return Before(list: 0..<0, rest: 1) }
        return Before(
            list: u32(table.starts + place * 4)..<u32(table.starts + place * 4 + 4),
            rest: Math.exp(-Double(bytes[table.rests + place]) / 50))
    }

    /// The first in `list` that isn't before `number`.
    private func search(_ number: Int, in list: Range<Int>, of table: Table) -> Int {
        var (low, high) = (list.lowerBound, list.upperBound)
        while low < high {
            let middle = (low + high) / 2
            if u32(table.list + middle * 4) >> 8 < number { low = middle + 1 } else { high = middle }
        }
        return low
    }

    private func likelihood(_ number: Int, after before: Before, in table: Table) -> Double {
        let alone = before.rest * Self.tenths[Int(bytes[table.alone + number])]
        let at = search(number, in: before.list, of: table)
        guard at < before.list.upperBound, case let entry = u32(table.list + at * 4), entry >> 8 == number else { return alone }
        return alone + Self.tenths[entry & 255]
    }

    /// How likely a word is after another and a hyphen, nil for two that are hardly ever seen so.
    func joined(_ word: String, to before: String, shares: [Double]) -> Double? {
        guard let number = number(of: word), let place = place(before + "-") else { return nil }
        var sum = 0.0
        for (share, table) in zip(shares, tables) {
            let list = self.before(place, in: table).list
            let at = search(number, in: list, of: table)
            guard at < list.upperBound, case let entry = u32(table.list + at * 4), entry >> 8 == number else { continue }
            sum += share * Self.tenths[entry & 255]
        }
        return sum > 0 ? sum : nil
    }

    /// How often a writer goes on in the other language, and does so with a new sentence.
    static let change = 0.06
    static let changeAtStart = 0.3
    /// A word neither language knows says nothing about them; one only the other knows is this likely here.
    static let foreign = 1e-7

    /// What to expect after some words, the last one last, "" for a sentence's start.
    /// - Parameter usual: how much each language counts for somebody before a word is known.
    /// - Parameter given: how much each counts here, when that is known already.
    public func next(after context: [String], usual: [Double]? = nil, shares given: [Double]? = nil) -> Next {
        let usual = usual ?? [Double](repeating: 1 / Double(tables.count), count: tables.count)
        var shares = given ?? usual
        var last: String?
        for word in context {
            let change = word.isEmpty ? Self.changeAtStart : Self.change
            let total = shares.reduce(0, +)
            shares = zip(shares, usual).map { (1 - change) * $0 / total + change * $1 }
            if !word.isEmpty, let number = number(of: word.last == "-" ? word.dropLast() : word[...]) {
                let place = last.flatMap(place)
                for (at, table) in tables.enumerated() {
                    shares[at] *= max(likelihood(number, after: before(place, in: table), in: table), Self.foreign)
                }
            }
            last = word
        }
        let total = shares.reduce(0, +)
        let place = last.flatMap(place)
        let change = last?.isEmpty != false ? Self.changeAtStart : Self.change
        shares = zip(shares, usual).map { (1 - change) * $0 / total + change * $1 }
        return Next(pairs: self, shares: shares, before: tables.map { before(place, in: $0) })
    }

    /// The words of a text that say what comes next, lowercase: the last few, "" where a sentence starts, "s-" with its hyphen.
    static func context(of text: String, count: Int = 8) -> [String] {
        var words: [String] = []
        var word = ""
        func end(hyphen: Bool = false) {
            let trimmed = word.drop { $0 == "'" }.dropLast { $0 == "'" }
            if !trimmed.isEmpty { words.append(trimmed + (hyphen ? "-" : "")) }
            word = ""
        }
        // The start of the text, or of what is read of it.
        let tail = text.suffix(count * 12)
        if tail.count == text.count { words.append("") }
        for character in tail {
            if Words.isWordCharacter(character) {
                word += Words.apostrophes.contains(character) ? "'" : character.lowercased()
                continue
            }
            end(hyphen: character == "-")
            if (TypingEngine.sentenceEnders.contains(character) || character.isNewline || character == ":"), words.last != "" {
                words.append("")
            }
        }
        end()
        return Array(words.suffix(count))
    }

    /// What is expected after some words.
    public struct Next: NextWords {
        let pairs: WordPairs
        /// How much each language counts, adding up to 1.
        public let shares: [Double]
        private let before: [Before]

        fileprivate init(pairs: WordPairs, shares: [Double], before: [Before]) {
            self.pairs = pairs
            self.shares = shares
            self.before = before
        }

        /// Whether the word is known to end with a hyphen, or without one.
        var hyphened: Bool?

        func probability(of word: String) -> Double? {
            pairs.number(of: Words.plain(word)).map { number in
                let p = probability(of: number)
                guard let hyphened else { return p }
                let share = Double(pairs.bytes[pairs.links + number]) / 255
                return p * (hyphened ? max(share, 0.001) : max(1 - share, 0.004))
            }
        }

        private func probability(of number: Int) -> Double {
            zip(shares, zip(before, pairs.tables)).reduce(0) {
                $0 + $1.0 * pairs.likelihood(number, after: $1.1.0, in: $1.1.1)
            }
        }

        /// The likeliest words that start with `prefix`, likeliest first: those that follow the word before, and in each
        /// language the commonest.
        func likeliest(_ count: Int, startingWith prefix: String) -> [String] {
            let range = pairs.range(startingWith: Words.plain(prefix).lowercased())
            guard !range.isEmpty else { return [] }
            var best: [(number: Int, p: Double)] = []
            for (share, (before, table)) in zip(shares, zip(before, pairs.tables)) where share > 0.02 {
                let from = pairs.search(range.lowerBound, in: before.list, of: table)
                let to = pairs.search(range.upperBound, in: before.list, of: table)
                for at in from..<max(to, from) {
                    let entry = pairs.u32(table.list + at * 4)
                    let p = share * WordPairs.tenths[entry & 255]
                    guard best.count < count * 2 || p > best[best.count - 1].p else { continue }
                    let number = entry >> 8
                    if let twice = best.firstIndex(where: { $0.number == number }) {
                        if best[twice].p >= p { continue }
                        best.remove(at: twice)
                    }
                    best.insert((number, p), at: best.firstIndex { $0.p < p } ?? best.count)
                    if best.count > count * 2 { best.removeLast() }
                }
            }
            let common = pairs.lexicon.mostFrequent(count: count, startingWith: prefix).compactMap(pairs.number(of:))
            return Set(best.map(\.number) + common).map { ($0, probability(of: $0)) }
                .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
                .prefix(count).map { pairs.spelling($0.0) }
        }
    }
}
