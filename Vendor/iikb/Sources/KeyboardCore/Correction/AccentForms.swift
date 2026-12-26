/// Ours, not iikb's. Letters that share a key: a tap on "a" can mean ă or â, and the taps can't tell. So the words on the same
/// keys ("fata", "fată", "față") are told apart by how common they are and by the words around them, and by whether this person
/// holds keys for accents at all. An accent typed by holding its key is meant, and never changed.
extension Corrector {
    /// How much likelier a form with accents must be than a word typed without them that is a word too ("fata").
    static let formLogOdds = 0.7
    /// The same for changing one once the word after it is known.
    static let revisedLogOdds = 0.7
    /// Somebody who held a key for one accent of the word would have for the others.
    static let halfAccentedLogProbability = Math.log(0.05)

    /// Whether two words are spelled on the same keys, one letter each.
    func isForm(_ word: String, of typed: String, on keys: LetterKeys) -> Bool {
        word.count == typed.count
            && zip(word.lowercased(), typed.lowercased()).allSatisfy { $0 == $1 || keys.key(of: $0) == keys.key(of: $1) }
    }

    /// The lexicon's words on the keys of `typed`, an accent already there kept.
    func forms(of typed: String, in lexicon: Lexicon) -> [String] {
        let keys = letters(lexicon)
        let letters = Array(typed.lowercased())
        guard letters.count <= Self.longestWord else { return [] }
        let choices: [[UInt8]] = letters.map { letter in
            guard let place = lexicon.index(of: letter) else { return [] }
            guard isPlain(letter, on: keys) else { return [place] }
            return lexicon.letters.indices.filter { keys.keys[$0] == keys.keys[Int(place)] }.map(UInt8.init)
        }
        var found = [(node: lexicon.root, word: "")]
        for choice in choices {
            guard !choice.isEmpty else { return [] }
            found = found.flatMap { entry in
                choice.compactMap { letter in
                    lexicon.child(entry.node, letter).map { ($0, entry.word + lexicon.letters[Int(letter)]) }
                }
            }
        }
        return found.filter { lexicon.logWord($0.node) != nil }.map(\.word)
    }

    /// Whether a letter is the one its key shows, so the key was tapped and not held.
    func isPlain(_ letter: Character, on keys: LetterKeys) -> Bool {
        keys.key(of: letter).map { $0 == letter.lowercased() } ?? true
    }

    /// Whether two words of the lexicon differ only in accents.
    func isAccentAway(_ word: String, from other: String) -> Bool {
        guard let lexicon, word.lowercased() != other.lowercased() else { return false }
        // "sau" and "s-au" are typed alike too.
        if other.contains("-"), !word.contains("-") {
            return isForm(other.filter { $0 != "-" }, of: word, on: letters(lexicon)) && lexicon.isWord(word)
        }
        return isForm(word, of: other, on: letters(lexicon)) && lexicon.isWord(word) && lexicon.isWord(other)
    }

    /// Whether a word has an accent that a tap alone can't type.
    func isAccented(_ word: String) -> Bool {
        guard let lexicon, case let keys = letters(lexicon) else { return false }
        return word.contains { !isPlain($0, on: keys) }
    }

    /// How likely this person is to have left out the accents of `word` where they typed `typed`.
    func accentsLeftOut(of word: String, typed: String, on keys: LetterKeys) -> Double {
        let accents = word.count(where: { !isPlain($0, on: keys) })
        guard accents > 0 else { return 0 }
        let held = typed.count(where: { !isPlain($0, on: keys) })
        if held >= accents { return 0 }
        return held > 0 ? Self.halfAccentedLogProbability : Math.log(memory.leavesOutAccents)
    }

    /// How much more or less likely you made it that `typed` stands for `word`, by fixing words by hand and by refusing ours.
    /// "ca" for "că" is refused at one place and right at the next, so an accent counts for little.
    func taught(_ word: String, typed: String, on keys: LetterKeys) -> Double {
        let times = memory.fix(typed, word)
        guard times != 0 else { return 0 }
        return Double(times) * (isForm(word, of: typed, on: keys) ? Self.taughtFormLogOdds : Self.taughtLogOdds)
    }

    static let taughtLogOdds = 2.0
    static let taughtFormLogOdds = 0.4

    /// `word` was put where `typed` had been. A word that is one was a change of mind.
    func recordFix(_ typed: String, to word: String) {
        guard lexicon?.isWord(typed) != true, !memory.isKept(typed) else { return }
        changeMemory { $0.recordFix(typed, word, by: 1) }
    }

    func recordRefusal(of word: String, for typed: String) {
        guard word.lowercased() != typed.lowercased(), !word.contains(" "), !typed.contains(" ") else { return }
        changeMemory { $0.recordFix(typed, word, by: -1) }
    }

    /// A correction that was refused before and is left alone now was right this time.
    func recordKept(_ word: String, for typed: String) {
        guard memory.fix(typed, word) < 0 else { return }
        changeMemory { $0.recordFix(typed, word, by: 1) }
    }

    /// Whether a word may be put in or offered. A few are known, so that they are not corrected, and only offered to those who
    /// use them.
    func mayOffer(_ word: String) -> Bool {
        guard !memory.isUnwanted(word) else { return false }
        guard let lexicon, lexicon.isQuiet(Words.plain(word).lowercased()) else { return true }
        return memory.count(of: Words.plain(word).lowercased()) > 1 || memory.isKept(word)
    }

    /// What a finished word could still be, to choose again when the next word is known: "as" is "aș" once "vrea" follows.
    struct SecondLook: Sendable {
        fileprivate struct Reading: Sendable {
            var word: String
            var logPosterior: Double
            /// On the same keys as what was typed.
            var isForm: Bool
            /// What the next word follows, when it is another one: "a" of "s-a".
            var last: String?
        }

        let typed: String
        let written: String
        fileprivate let readings: [Reading]
        fileprivate let pairs: WordPairs
        fileprivate let context: [String]
        /// How much each language counts for this person.
        fileprivate let usual: [Double]

        /// The word with the hyphen that was left out, when a word that isn't settled yet says so, whichever accents that one gets:
        /// "dus" is "duș" after "sau", and stays after "s-au".
        /// - Parameter following: its accent forms, and how likely each was typed so.
        func hyphenated(before following: [(word: String, weight: Double)]) -> String? {
            guard readings.contains(where: { $0.last != nil }) else { return nil }
            var (best, others) = ((word: "", score: -Double.infinity), -Double.infinity)
            for form in following {
                let shares = pairs.next(after: context + [form.word], usual: usual).shares
                for reading in readings {
                    let after = pairs.next(after: [Words.plain(reading.last ?? reading.word).lowercased()], shares: shares)
                    guard let likely = after.probability(of: form.word), likely > 0 else { continue }
                    let score = reading.logPosterior + form.weight + Math.log(likely)
                    if reading.last == nil {
                        others = max(others, score)
                    } else if score > best.score {
                        best = (Words.matchCase(reading.word, to: typed[...]), score)
                    }
                }
            }
            return best.score - others > Corrector.tuning["hyphenLater"] ? best.word : nil
        }

        func reconsider(before following: String, hyphened: Bool) -> String {
            let next = Words.plain(following).lowercased()
            guard pairs.number(of: next) != nil else { return written }
            let shares = pairs.next(after: context + [next], usual: usual).shares
            var best = (word: written, score: -Double.infinity)
            var current = -Double.infinity
            for reading in readings {
                let before = Words.plain(reading.last ?? reading.word).lowercased() + (hyphened ? "-" : "")
                let after = pairs.next(after: [before], shares: shares)
                let score = reading.logPosterior + Math.log(max(after.probability(of: next) ?? 0, .leastNormalMagnitude))
                let word = Words.matchCase(reading.word, to: typed[...])
                if word == written { current = score }
                let margin =
                    word == written ? 0
                    : reading.last != nil ? Corrector.tuning["hyphenLater"]
                    : reading.isForm ? Corrector.revisedLogOdds : Corrector.revisedWordLogOdds
                if score - margin > best.score { best = (word, score - margin) }
            }
            return best.score > current ? best.word : written
        }
    }

    /// What the sentence model chooses among for a finished word: its likeliest whole readings with the text before it, as in
    /// training. Nothing without the model, or for a word that was kept or is a name.
    struct SentenceLook: Sendable {
        let typed: String
        let readings: [SentenceModel.Reading]
    }

    func sentenceReadings(for typed: TypedWord, after context: String) -> SentenceLook? {
        guard sentence != nil, !typed.text.isEmpty, !Words.hasDigitInside(typed.text), names[typed.text.lowercased()] == nil, !memory.isKept(typed.text), habit(for: typed) == nil else { return nil }
        let readings = readings(of: typed, after: context)
        return readings.count > 1 ? SentenceLook(typed: typed.text, readings: readings) : nil
    }

    /// The likeliest whole readings of a word, those with a hyphen that was left out among them. Training takes them from here too.
    func readings(of typed: TypedWord, after context: String) -> [SentenceModel.Reading] {
        guard let lexicon else { return [] }
        let ranked = inContext(ranked(typed), typed, context: context, lexicon).filter { !$0.isCompletion }
        let whole = ranked.prefix(SentenceModel.readings)
            .map { SentenceModel.Reading(word: $0.word, taps: $0.logLikelihood, score: $0.logPosterior) }
        guard Self.tuning["sentenceHyphens"] > 0, let best = ranked.first else { return whole }
        let likelihood = ranked.first(where: \.isLiteral)?.logLikelihood ?? best.logLikelihood
        let joined = hyphenated(typed, context: context, likelihood: likelihood).prefix(3)
            .map { SentenceModel.Reading(word: $0.word, taps: likelihood, score: $0.logPosterior) }
        return joined.isEmpty ? whole : Array((whole + joined).sorted { $0.score > $1.score }.prefix(SentenceModel.readings))
    }

    /// The reading the sentence model prefers to `written` by more than the margin, or nil. `sentence` is the text from the
    /// sentence's start through the word after, and `range` is the written word in it.
    /// - Parameter keeps: whether to give back the written word when it is surely better than any with a hyphen.
    func sentenceChoice(
        _ look: SentenceLook, written: String, at range: Range<String.Index>, in sentence: String, keeps: Bool = false
    ) -> String? {
        guard let model = self.sentence, let lexicon else { return nil }
        var readings = look.readings
        let came = Words.plain(written).lowercased()
        // "dont" was made "don't", and "nam" "n-am", with more reason than it has to change them again: "can't" must never become
        // "can".
        guard !came.contains("-"), !came.contains("'") || Self.tuning["sentenceKeepsApostrophes"] == 0 else { return nil }
        // A word typed as it is written, and in the dictionary, is likely meant.
        let isTyped = came == Words.plain(look.typed).lowercased() && lexicon.isWord(came)
        if !readings.contains(where: { $0.word.lowercased() == came }) {
            // As in training: what was written, behind every reading.
            readings = Array(readings.prefix(SentenceModel.readings - 1))
            readings.append(
                .init(word: came, taps: (readings.map(\.taps).min() ?? 0) - 5, score: (readings.map(\.score).min() ?? 0) - 5))
        }
        let weights = model.weigh(readings, at: range, in: sentence, written: came)
        guard let now = readings.firstIndex(where: { $0.word.lowercased() == came }) else { return nil }
        if keeps, zip(readings, weights).allSatisfy({ !$0.word.contains("-") || weights[now] - $1 > Self.tuning["sentence"] }) {
            return written
        }
        guard let best = weights.indices.max(by: { weights[$0] < weights[$1] }), best != now, mayOffer(readings[best].word),
            weights[best] - weights[now] > Self.tuning["sentence"] + (isTyped ? Self.tuning["sentenceTyped"] : 0)
        else { return nil }
        return Words.matchCase(readings[best].word, to: written[...])
    }

    /// Nothing for a word that was kept, picked or is a name: those are settled.
    func secondLook(at typed: TypedWord, written: String, after context: String, hyphened: Bool) -> SecondLook? {
        guard let lexicon, let pairs, !typed.text.isEmpty, !Words.hasDigitInside(typed.text), names[typed.text.lowercased()] == nil, !memory.isKept(typed.text), habit(for: typed) == nil
        else { return nil }
        let keys = letters(lexicon)
        let ranked = inContext(ranked(typed), typed, context: context, lexicon, hyphened: hyphened)
        guard let now = ranked.first(where: { Words.matchCase($0.word, to: typed.text[...]) == written && !$0.isCompletion })
        else { return nil }
        let isKnown = isKnown(typed)
        let hit = ranked.first { !$0.isCompletion && isForm($0.word, of: typed.text, on: keys) }
        let readings = ranked.filter { candidate in
            guard !candidate.isCompletion, candidate.logPosterior > now.logPosterior - Self.lookedAt else { return false }
            if candidate.word == now.word { return true }
            guard mayOffer(candidate.word) else { return false }
            if isForm(candidate.word, of: typed.text, on: keys) { return true }
            return lexicon.isWord(candidate.word) && (hit.map { reaches(candidate, from: $0, typed: typed, isKnown: isKnown) } ?? true)
        }
        let missed =
            hyphened
            ? []
            : hyphenated(typed, context: context, likelihood: ranked.first(where: \.isLiteral)?.logLikelihood ?? now.logLikelihood)
                .prefix(3).filter { $0.logPosterior > now.logPosterior - Self.lookedAt && mayOffer($0.word) }
        guard readings.count + missed.count > 1 else { return nil }
        return SecondLook(
            typed: typed.text, written: written,
            readings: readings.map {
                .init(word: $0.word, logPosterior: $0.logPosterior, isForm: isForm($0.word, of: typed.text, on: keys))
            } + missed.map { .init(word: $0.word, logPosterior: $0.logPosterior, isForm: true, last: $0.last) }, pairs: pairs, context: WordPairs.context(of: context), usual: memory.languageShares)
    }

    /// Another word than the one written has to be this much likelier once the next one is known, and further behind it than
    /// this before, it isn't looked at again.
    static let revisedWordLogOdds = 2.0
    static let lookedAt = 12.0
}
