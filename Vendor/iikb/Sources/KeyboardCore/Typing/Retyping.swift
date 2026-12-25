/// Ours: going back to a word and writing it again says more than anything else what was meant. Right after it, or later by
/// tapping into it, it teaches the same as undoing a correction.
struct Retyping: Sendable {
    /// A word that was finished: what the keys said, and what stood there afterward.
    struct Finished: Sendable {
        var typed: String
        var word: String
        var previous: String?
        var earlier: String?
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

    static let remembered = 60

    mutating func finish(_ word: Finished) {
        // Whoever went on after a correction was taken back meant it.
        tookBack = nil
        guard !word.word.contains(" ") else { return }
        finished = finished.suffix(Self.remembered - 1) + [word]
    }

    mutating func revise(_ word: String, to other: String) {
        if let at = finished.lastIndex(where: { $0.word == word }) { finished[at].word = other }
    }

    func typed(for word: String) -> Finished? { finished.last { $0.word == word } }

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
        // A word typed just now is in the history.
        guard text.owned < Words.current(in: text.before).count || word.count > Words.current(in: text.before).count else { return }
        retyping.visited = Retyping.Visited(word: word, head: head)
    }

    /// The word that was deleted where `word` now ends at the caret, if one was.
    mutating func findReplaced(by word: Substring) {
        retyping.replaced = nil
        let erased = history.takeErased()
        if let erased, erased.end - erased.text.count == text.owned - word.count {
            retyping.replaced = erased.text
        } else if let visited = retyping.visited, visited.head == Self.head(text.before, word),
            !(text.after?.first.map(Words.isWordCharacter) ?? false)
        {
            retyping.replaced = visited.word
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
        retyping.replaced = visited.word
        let before = String(known.before.dropLast(Words.current(in: known.before).count))
        let context = Words.context(before: before[before.endIndex...], in: before)
        learnReplaced(by: word, after: context)
        learner.record(word, after: context.previous, earlier: context.earlier)
    }

    /// A word took the place of another: what we had made of it may have been wrong. It was when what was typed is nearer to it
    /// than what we wrote. A word that is far from both says nothing.
    mutating func learnReplaced(by word: String, after context: (previous: String?, earlier: String?)) {
        guard let replaced = retyping.replaced else { return }
        retyping.replaced = nil
        guard let learner, replaced.lowercased() != word.lowercased(), !word.contains(" ") else { return }
        let old = retyping.typed(for: replaced)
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
        note(isBack ? .takenBack : .byHand, typed: first, became: isBack ? replaced : word, before: context.previous, taps: typing.letters)
        if let old, old.word != old.typed {
            guard isBack || Retyping.distance(old.typed, word) < Retyping.distance(old.word, word) else { return }
            learner.recordRefusal(of: old.word, for: old.typed)
        }
        if isBack {
            if !learner.isAccentAway(word, from: replaced) { learner.changeMemory { $0.keep(word) } }
        } else {
            learner.recordFix(first, to: word)
        }
    }
}
