/// Ours: going back to a word and writing it again says more than anything else what was meant. Right after it, or later by
/// tapping into it, it teaches the same as undoing a correction.
struct Retyping: Sendable {
    /// A word that was finished: what the keys said, and what stood there afterward.
    struct Finished: Sendable {
        var typed: String
        var word: String
        var previous: String?
        var earlier: String?
        var taps: [Tap] = []
        /// The word before it as it stands now, which may have been changed since.
        var after: String?

        init(typed: String, word: String, previous: String?, earlier: String?, taps: [Tap] = []) {
            (self.typed, self.word, self.previous, self.earlier, self.taps, after) = (typed, word, previous, earlier, taps, previous)
        }
    }

    /// A word the caret went back into, as it was, and the text right before it.
    struct Visited: Sendable {
        var word: String
        var head: String
    }

    /// A correction that delete took back: that kept the word as it was typed, unless it is deleted too.
    struct TakenBack: Sendable {
        var typed: String
        var refused: String
        /// It had been kept before.
        var wasKept: Bool
    }

    private(set) var finished: [Finished] = []
    var tookBack: TakenBack?
    var visited: Visited?
    /// The word that stood where the one being written now goes.
    var replaced: String?
    /// It was changed by going back into it, not deleted: it is still counted among the words that were written.
    var isStillCounted = false

    static let remembered = 60

    mutating func finish(_ word: Finished) {
        // Whoever went on after a correction was taken back meant it.
        tookBack = nil
        guard !word.word.contains(" ") else { return }
        finished = finished.suffix(Self.remembered - 1) + [word]
    }

    mutating func revise(_ word: String, to other: String) {
        if let at = finished.lastIndex(where: { $0.word == word }) { revise(at, to: other) }
    }

    /// The one after this word, if it was written there.
    mutating func revise(_ word: String, after previous: String?, to other: String) {
        if let at = place(of: word, after: previous) { revise(at, to: other) }
    }

    private mutating func revise(_ at: Int, to other: String) {
        let old = Words.plain(finished[at].word.lowercased())
        finished[at].word = other
        if at + 1 < finished.count, finished[at + 1].after == old { finished[at + 1].after = Words.plain(other.lowercased()) }
    }

    /// The last time it was written.
    func typed(for word: String) -> Finished? { finished.last { $0.word == word } }

    /// The last time it was written after this word. Elsewhere the same word may have been typed another way, or not here at all.
    func typed(for word: String, after previous: String?) -> Finished? { place(of: word, after: previous).map { finished[$0] } }

    private func place(of word: String, after previous: String?) -> Int? {
        finished.lastIndex { $0.word == word && $0.after == previous }
    }

    /// The keys are elsewhere now: where the taps were says nothing any more.
    mutating func forgetTaps() {
        for at in finished.indices { finished[at].taps = [] }
    }

    /// How many letters have to be changed, added, dropped or swapped with the next to make one word into the other.
    static func distance(_ a: String, _ b: String) -> Int {
        let (a, b) = (Array(a.lowercased()), Array(b.lowercased()))
        var rows = [Array(0...b.count)]
        for i in a.indices {
            var row = [i + 1]
            for j in b.indices {
                var best = min(rows[i][j] + (a[i] == b[j] ? 0 : 1), rows[i][j + 1] + 1, row[j] + 1)
                if i > 0, j > 0, a[i] == b[j - 1], a[i - 1] == b[j] { best = min(best, rows[i - 1][j - 1] + 1) }
                row.append(best)
            }
            rows.append(row)
        }
        return rows[a.count][b.count]
    }

    /// Whether one may be a slip of the other. Far apart, somebody changed their mind.
    static func isNear(_ typed: String, _ word: String) -> Bool { distance(typed, word) <= max(1, typed.count / 2) }
}

extension TypingEngine {
    /// The text before the word at the caret, enough of it to know the place again.
    private static func head(_ before: String, _ word: Substring) -> String { String(before.dropLast(word.count).suffix(24)) }

    /// The whole word around the caret.
    private static func whole(_ text: TextState) -> (word: String, head: String) {
        let word = Words.current(in: text.before)
        return (String(word) + (text.after ?? "").prefix(while: Words.isWordCharacter), head(text.before, word))
    }

    /// Before a key changes the text: is it a word that was finished before?
    mutating func noticeVisit() {
        guard !traits.isPrivate, typing.letters.isEmpty, text.selected.isEmpty else { return }
        let (word, head) = Self.whole(text)
        guard !word.isEmpty, retyping.visited?.head != head else { return }
        // What came whole is not ours to learn from.
        let current = Words.current(in: text.before).count
        guard !text.given.holds(word.count, endingBack: current - word.count) else { return }
        // A word typed just now is in the history.
        guard text.owned < Words.current(in: text.before).count || word.count > Words.current(in: text.before).count else { return }
        retyping.visited = Retyping.Visited(word: word, head: head)
    }

    /// The word at the caret as it was before somebody went back into it and changed it, or as it is.
    func original(of word: String) -> String {
        guard let visited = retyping.visited, visited.head == Self.whole(text).head else { return word }
        return visited.word
    }

    /// The word that was deleted where `word` now ends at the caret, if one was.
    mutating func findReplaced(by word: Substring) {
        (retyping.replaced, retyping.isStillCounted) = (nil, false)
        let erased = history.takeErased()
        if let erased, erased.end - erased.text.count == text.owned - word.count {
            retyping.replaced = erased.text
        } else if let visited = retyping.visited, visited.head == Self.head(text.before, word),
            !(text.after?.first.map(Words.isWordCharacter) ?? false)
        {
            (retyping.replaced, retyping.isStillCounted) = (visited.word, true)
        }
        retyping.visited = nil
    }

    /// Whether this is what was typed there the first time, before we changed it.
    func insists(on word: String) -> Bool {
        guard let replaced = retyping.replaced, let first = retyping.typed(for: replaced), first.word != first.typed else { return false }
        return first.typed.lowercased() == word.lowercased()
    }

    /// The caret left a word it had gone back into, without a space.
    mutating func leaveVisited(_ known: TextState) {
        defer { retyping.visited = nil }
        guard let visited = retyping.visited, let learner else { return }
        let (word, head) = Self.whole(known)
        guard head == visited.head, !word.isEmpty, word != visited.word else { return }
        (retyping.replaced, retyping.isStillCounted) = (visited.word, true)
        let before = String(known.before.dropLast(Words.current(in: known.before).count))
        let context = known.context(before: before[before.endIndex...], in: before)
        learnReplaced(by: word, after: context)
        learner.record(word, after: context.previous, earlier: context.earlier)
    }

    /// A word took the place of another: what we had made of it may have been wrong. It was when what was typed is nearer to it
    /// than what we wrote. A word that is far from both says nothing. One picked from the bar was picked instead of ours.
    mutating func learnReplaced(by word: String, after context: (previous: String?, earlier: String?), isPicked: Bool = false) {
        guard let replaced = retyping.replaced else { return }
        retyping.replaced = nil
        guard let learner, replaced.lowercased() != word.lowercased(), !word.contains(" ") else { return }
        let old = retyping.typed(for: replaced, after: context.previous)
        // Or a mistake would look more like a word of theirs each time they correct it.
        if retyping.isStillCounted, let old { learner.forget(replaced, after: old.previous, earlier: old.earlier) }
        retyping.isStillCounted = false
        let first = old?.typed ?? replaced
        let isBack = first.lowercased() == word.lowercased()
        if let back = retyping.tookBack, back.typed.lowercased() == first.lowercased(), !isBack {
            // Delete was meant to delete: what it brought back was not wanted.
            retyping.tookBack = nil
            learner.changeMemory { memory in
                if !back.wasKept { memory.stopKeeping(back.typed) }
                memory.recordFix(back.typed, back.refused, by: 1)
            }
            guard Retyping.distance(back.typed, word) < Retyping.distance(back.refused, word) else { return }
        }
        guard isBack || Retyping.isNear(first, word) else { return }
        note(
            isBack ? .takenBack : isPicked ? .picked : .byHand, typed: first, became: isBack ? replaced : word,
            instead: isBack || first == replaced ? nil : replaced, before: context.previous,
            taps: typing.letters.isEmpty ? old?.taps ?? [] : typing.letters)
        if isBack, isPicked { tally.undone += 1 }
        if let old, old.word != old.typed {
            guard isBack || isPicked || Retyping.distance(old.typed, word) < Retyping.distance(old.word, word) else { return }
            learner.recordRefusal(of: old.word, for: old.typed)
        }
        if isBack {
            if !learner.isAccentAway(word, from: replaced) { learner.changeMemory { $0.keep(word) } }
        } else {
            learner.recordFix(first, to: word)
        }
    }
}
