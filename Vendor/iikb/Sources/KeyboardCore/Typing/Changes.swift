/// Ours: a correction whose text still stands, for the button above the keys that takes it back later than delete can.
struct Change: Hashable, Sendable {
    var original: String
    var replacement: String
    /// Where the replacement ends, counted as `TextState.owned` counts.
    var end: Int
    /// What was typed, when a correction was corrected again: taking it back twice goes all the way.
    var typed: String?
    /// The sentence model's.
    var isRevised = false
}

extension TypingEngine {
    /// How many characters after it are written again to take one back.
    static let changeReach = 40

    /// The last correction that can still be taken back.
    private var lastChange: Change? {
        guard panel == nil, text.selected.isEmpty, let change = changes.last, change.end <= text.owned,
            change.end >= change.replacement.count, case let since = text.owned - change.end, since <= Self.changeReach,
            text.before.dropLast(since).hasSuffix(change.replacement),
            // What stands before a return may have been sent.
            !text.before.suffix(since).contains(where: \.isNewline)
        else { return nil }
        return change
    }

    /// What the button would bring back, nil when there is nothing to take back.
    public var undoable: String? { lastChange?.original }

    /// A correction was written, and nothing after it yet.
    mutating func changed(_ original: String, to replacement: String, trailing: Int = 0, typed: String? = nil, isRevised: Bool = false) {
        changes.append(
            Change(original: original, replacement: replacement, end: text.owned - trailing, typed: typed, isRevised: isRevised))
        changes = changes.suffix(8)
    }

    /// The last `count` characters are about to be replaced, and the corrections in them are gone. So is one that a letter is
    /// added to: "the" is another word in "then".
    mutating func forgetChanges(inLast count: Int, for string: String) {
        let kept = text.owned - count
        let goesOn = string.first.map(Words.isWordCharacter) == true
        changes.removeAll { $0.end > kept || $0.end == kept && goesOn }
    }

    /// Takes the last correction back. All that was typed since stays, also the word in progress.
    /// - Parameter shown: what the button said it brings back. If that is not the last one any more, nothing happens.
    @discardableResult
    public mutating func undoChange(to shown: String, in document: some TextDocument) -> Bool {
        attach(document)
        guard makeSure(of: document), let change = lastChange, change.original == shown else { return false }
        let tail = String(text.before.suffix(text.owned - change.end))
        // They are learned from where they stand, so they are taken out and put in again.
        let later = history.words(after: change.end)
        let shift = change.original.count - change.replacement.count
        history.close()
        // First as much as was there, then the rest: a field that is full refuses all of what is too long, not only its end.
        let (length, whole) = (change.replacement.count + tail.count, change.original + tail)
        write(String(whole.prefix(length)), replacing: length, in: document)
        if whole.count > length { write(String(whole.dropFirst(length)), in: document) }
        revert = nil
        changes.removeAll { $0 == change }
        if let typed = change.typed, typed != change.original {
            changed(typed, to: change.original, trailing: tail.count)
        }
        let head = String(text.before.dropLast(tail.count))
        let word = Words.current(in: head)
        let context = Words.context(before: word, in: head)
        if word == change.original[...] { count(change.original, after: context, trailing: tail.count) }
        for (place, var next) in later.enumerated() {
            next.end += shift
            // A word after a period has none before it.
            let (was, now) = (Words.plain(change.replacement).lowercased(), Words.plain(change.original).lowercased())
            if place == 0, next.previous == was { next.previous = now }
            if place == 1, next.earlier == was { next.earlier = now }
            history.count(next, in: learner)
        }
        keep(change.original, over: change.replacement)
        learner?.recordRefusal(of: change.replacement, for: change.original)
        retyping.revise(change.replacement, to: change.original)
        if later.isEmpty, pending?.word == change.replacement { pending?.word = change.original }
        note(.takenBack, typed: change.original, became: change.replacement, before: context.previous)
        tally.undone += 1
        if change.isRevised { tally.revisedUndone += 1 }
        history.close()
        refreshShift()
        suggestionsChanged()
        return true
    }

    /// What was typed is meant. A word nobody knows is then kept for good. "ca" is not: it was "ca" here, and is "că" elsewhere.
    mutating func keep(_ word: String, over other: String?) {
        let isAccent = corrector?.isAccentAway(word, from: other ?? word) == true
        history.choose(word, over: other, keeping: !isAccent, in: learner)
    }
}
