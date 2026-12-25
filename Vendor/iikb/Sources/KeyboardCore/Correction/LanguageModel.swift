/// Ours: what comes next after the words before, from iikb's `Network` or from our `WordPairs`.
protocol NextWords {
    func likeliest(_ count: Int, startingWith prefix: String) -> [String]
}

/// P(word | previous word), from the lexicon and what you've typed.
///
/// Every level backs off to the next with Witten-Bell weights, which come from the counts themselves (a context
/// seen N times with T different words trusts itself N / (N + T)): your next-word counts in the app you're in → your
/// next-word counts → your word counts in the app → your word counts → the lexicon → a word the lexicon doesn't know,
/// spelled letter by letter from the lexicon's letters. Each word's count in a context gives `discount` to the level
/// below (absolute discounting), since a word seen there once is mostly chance and shouldn't outrank a word the level
/// below knows far better. How often you keep new words is itself learned: (new + 1) / (all + 2), Laplace's rule of
/// succession.
struct LanguageModel {
    let lexicon: Lexicon
    let memory: TypingMemory
    let novelty: Double
    let app: AppWords?
    /// The letters a word the lexicon doesn't know is spelled with: its own, and any a key shows (`LetterKeys`).
    let letters: [String]
    /// ln P(each letter) of such a word.
    let spellingLogProbability: Double
    /// Ours: knows what words look like, where there are pairs.
    var pairs: WordPairs?

    /// ln P(spelling) of a word the lexicon doesn't know.
    private func spelled(_ word: String) -> Double {
        pairs?.spelled(word) ?? spellingLogProbability * Double(word.count + 1)
    }

    static let discount = 0.5

    /// `novel` is `novel(in:lexicon:)`, when the caller keeps it counted.
    init(
        lexicon: Lexicon, memory: TypingMemory, novel: Int? = nil, app: AppWords? = nil, letters: [String]? = nil,
        pairs: WordPairs? = nil
    ) {
        self.pairs = pairs
        self.app = app
        self.lexicon = lexicon
        self.memory = memory
        self.letters = letters ?? lexicon.letters
        spellingLogProbability = -Math.log(Double(self.letters.count))
        let novel = novel ?? Self.novel(in: memory, lexicon: lexicon)
        novelty =
            pairs == nil
            ? (Double(novel) + 1) / (Double(memory.total) + 2)
            : (Double(novel) + 200 * Self.unknown) / Double(memory.total + 200)
    }

    /// How many of the words you've typed the lexicon doesn't know.
    static func novel(in memory: TypingMemory, lexicon: Lexicon) -> Int {
        memory.counts.reduce(0) { $0 + (lexicon.logProbability(of: $1.key) == nil ? $1.value : 0) }
    }

    func logProbability(_ word: String, after previous: String?) -> Double {
        Math.log(probability(word, after: previous, earlier: nil, over: unigram(word)))
    }

    /// The same for the word you'll type next, after both words before it, with what the network `expected` from the
    /// text before under your next-word counts. Corrections leave the network out: its vocabulary is the corpus's
    /// commonest words, so it would push the rest down. Over the network your counts trust themselves N / (N + 4T), after
    /// one word and after two alike: on the dev people of `scripts/eval people`, Enron's email and NUS's texts, 2 to 4
    /// rank best and 8 to 64 fall behind, with each person's own fine-tuned network as with the shipped one, and 3
    /// pushes everyday words out of the bar on Bassim's own memory (scripts/gate).
    /// `previous` is "" at a sentence's start and nil when unknown; `earlier` is the word before it, read the same way.
    func predictor(after previous: String?, earlier: String?, expected: (any NextWords)?) -> (String) -> Double {
        { word in
            if let pairs = expected as? WordPairs.Next {
                return Math.log(
                    probability(
                        word, after: previous, earlier: earlier, over: usual(word, over: pairs.probability(of: word) ?? 0),
                        trusting: 2))
            }
            let below = unigram(word)
            guard let expected = expected as? Network.Next else {
                return Math.log(probability(word, after: previous, earlier: earlier, over: below))
            }
            return Math.log(
                probability(
                    word, after: previous, earlier: earlier, over: expected.probability(of: word, below: below),
                    trusting: 4))
        }
    }

    private func probability(
        _ word: String, after previous: String?, earlier: String?, over corpus: Double, trusting trust: Double = 1
    ) -> Double {
        var p = corpus
        for context in TypingMemory.contexts(previous, earlier) {
            p = Self.context(memory.count(of: word, after: context), over: p, trusting: trust)
        }
        guard let app, let previous else { return p }
        return Self.context(app.count(of: word, after: previous), over: p, trusting: trust)
    }

    private static func context(
        _ seen: (count: Int, total: Int, types: Int), over p: Double, trusting trust: Double
    ) -> Double {
        guard seen.total > 0 else { return p }
        let below = trust * Double(seen.types)
        return (max(Double(seen.count) - discount, 0) + (below + discount * Double(seen.types)) * p)
            / (Double(seen.total) + below)
    }

    private func unigram(_ word: String) -> Double {
        var p = lexical(word)
        if memory.total > 0 { p = Self.words((memory.count(of: word), memory.total, memory.counts.count), over: p) }
        if let app { p = Self.words(app.count(of: word), over: p) }
        return p
    }

    /// Ours: P(word) from the word pairs, and a growing part of it from how often you type the word.
    private func usual(_ word: String, over known: Double) -> Double {
        let p = (1 - novelty) * known + novelty * Math.exp(spelled(word))
        guard memory.total > 0 else { return p }
        let own = Self.mostOwn * Double(memory.total) / Double(memory.total + 1000)
        return (1 - own) * p + own * Double(memory.count(of: word)) / Double(memory.total)
    }

    /// Ours: how many words are ones the lexicon lacks, before it is known for this person.
    static let unknown = 0.03

    /// The most your own words count beside the word pairs.
    static let mostOwn = 0.2

    private static func words(_ seen: (count: Int, total: Int, types: Int), over p: Double) -> Double {
        guard seen.total > 0 else { return p }
        return (Double(seen.count) + Double(seen.types) * p) / Double(seen.total + seen.types)
    }

    func lexical(_ word: String) -> Double {
        let known = lexicon.logProbability(of: word).map(Math.exp) ?? 0
        return (1 - novelty) * known + novelty * Math.exp(spelled(word))
    }

    /// P(next letter | the letters so far), over the lexicon and novel spellings, and P(the word ends here) as `" "`.
    /// Before a word starts, `" "` is how often you type a second space, by the rule of succession.
    func next(after prefix: String) -> [String: Double] {
        let length = Double(prefix.count)
        let node = lexicon.node(for: prefix)
        let novel = { (letters: Double) in novelty * Math.exp(spellingLogProbability * letters) }
        let mass = { (node: Lexicon.Node?) in node.map { (1 - novelty) * Math.exp(lexicon.logMass($0)) } ?? 0 }
        let total = mass(node) + novel(length)
        var result: [String: Double] = [:]
        for (index, letter) in letters.enumerated() {
            let child = index < lexicon.letters.count ? node.flatMap { lexicon.child($0, UInt8(index)) } : nil
            result[letter] = (mass(child) + novel(length + 1)) / total
        }
        if prefix.isEmpty {
            let space = (Double(memory.spacesAfterSpace) + 1) / (Double(memory.keysAfterSpace) + 2)
            for (key, p) in result { result[key] = p * (1 - space) }
            result[" "] = space
        } else {
            let ends = node.flatMap(lexicon.logWord).map { (1 - novelty) * Math.exp($0) } ?? 0
            result[" "] = (ends + novel(length + 1)) / total
        }
        return result
    }
}
