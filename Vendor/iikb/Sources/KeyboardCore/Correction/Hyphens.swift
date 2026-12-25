/// Ours: Romanian words that are written together with a hyphen, for those who leave it out: "nam" is "n-am", "dami" is "dă-mi".
/// Without it the letters are read as a slip for another word, and "nam" became "am", which says the opposite.
extension Corrector {
    struct Hyphenated: Sendable {
        var word: String
        /// What the next word follows: "am" of "n-am".
        var last: String
        var logPosterior: Double
    }

    /// What was typed read as two words with a hyphen, likeliest first. Only pairs that are often seen so.
    /// - Parameter likelihood: how well the taps fit the letters that were typed.
    func hyphenated(_ typed: TypedWord, context: String, likelihood: Double) -> [Hyphenated] {
        let letters = Array(typed.text.lowercased())
        // "Nuti" inside a sentence is a name.
        if typed.previous != "", typed.text.first?.isUppercase == true, typed.text.dropFirst().contains(where: \.isLowercase) { return [] }
        guard let lexicon, let pairs, (2...14).contains(letters.count), letters.allSatisfy(\.isLetter),
            var expected = expected(after: context) as? WordPairs.Next
        else { return [] }
        expected.hyphened = true
        let keys = self.letters(lexicon)
        var found: [Hyphenated] = []
        for at in 1..<letters.count {
            let tails = forms(of: String(letters[at...]), in: lexicon)
            // One side is short, unless it is "într", which never stands alone; and one letter lost its vowel to the next word's:
            // "n-am", never "d-nă".
            guard !tails.isEmpty, min(at, letters.count - at) <= 2 || letters[..<at].suffix(3) == ["n", "t", "r"] else { continue }
            guard at > 1 || "aeiouăâî".contains(letters[1]) else { continue }
            for head in forms(of: String(letters[..<at]), in: lexicon) {
                guard let first = expected.probability(of: head), first > 0 else { continue }
                for tail in tails {
                    guard let second = pairs.joined(tail, to: head, shares: expected.shares) else { continue }
                    let word = head + "-" + tail
                    // Refused once, "sau" may still be "s-au" at the next place.
                    let taught = Double(memory.fix(typed.text.lowercased(), word)) * Self.taughtFormLogOdds
                    found.append(
                        Hyphenated(
                            word: word, last: tail,
                            logPosterior: likelihood + Math.log(first) + Math.log(second) + taught + Self.tuning["hyphenLeftOut"]
                                + accentsLeftOut(of: head + tail, typed: typed.text, on: keys)))
                }
            }
        }
        return found.sorted { $0.logPosterior > $1.logPosterior }
    }

    /// The word before with its hyphen, when this one says that it was left out.
    func hyphenated(_ look: SecondLook, before typed: TypedWord) -> String? {
        guard let lexicon, typed.text.allSatisfy(\.isLetter), case let keys = letters(lexicon) else { return nil }
        return look.hyphenated(
            before: forms(of: typed.text.lowercased(), in: lexicon).map { ($0, accentsLeftOut(of: $0, typed: typed.text, on: keys)) })
    }

    /// Two words that were thought to miss their space, with a hyphen when they are likelier so: "intrun" is "într-un", not "într un".
    func withHyphen(_ split: String, of typed: TypedWord, context: String?) -> String? {
        let words = split.lowercased().split(separator: " ").map(String.init)
        guard words.count == 2, let context, let pairs, var expected = expected(after: context) as? WordPairs.Next,
            let joined = hyphenated(typed, context: context, likelihood: 0).first,
            joined.word.prefix(while: { $0 != "-" }).count == words[0].count
        else { return nil }
        expected.hyphened = false
        let second = pairs.next(after: [words[0]], shares: expected.shares).probability(of: words[1]) ?? 0
        let apart = (expected.probability(of: words[0]) ?? 0) * second
        return joined.logPosterior > Math.log(max(apart, .leastNormalMagnitude)) ? joined.word : nil
    }

    /// The hyphenated words that take the place of what was typed, when they are clearly likelier than any one word.
    func missedHyphen(_ typed: TypedWord, context: String?, among ranked: [Candidate]) -> String? {
        guard let context, let best = ranked.first(where: { !$0.isCompletion }) else { return nil }
        let literal = ranked.first(where: \.isLiteral)?.logLikelihood ?? best.logLikelihood
        guard let first = hyphenated(typed, context: context, likelihood: literal).first else { return nil }
        let margin = Self.tuning[lexicon.map { forms(of: typed.text, in: $0).isEmpty } == true ? "hyphen" : "hyphenKnown"]
        return first.logPosterior - best.logPosterior >= margin ? first.word : nil
    }
}
