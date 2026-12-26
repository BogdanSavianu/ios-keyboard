struct Revert: Hashable {
    var original: String
    var replacement: String
    var following: String?
    var typedFollowing: String?
    var trailing: String?
    var offered = false
    /// Ours: a hyphen where the two words have one.
    var between = " "
    /// Ours: the sentence model's change.
    var isRevised = false
    /// Ours: no correction, but a shortcut's text.
    var isShortcut = false

    var offeredText: String { original + ((typedFollowing ?? following).map { between + $0 } ?? "") }
    var suffix: String { following.map { between + $0 } ?? "" }

    func isCommitted(before text: String?) -> Bool {
        guard let trailing, !offered else { return false }
        return text?.hasSuffix(replacement + suffix + trailing) == true
    }

    func isOffered(before text: String) -> Bool {
        offered && text.hasSuffix(replacement + suffix)
    }
}

/// A space tap that may have been a letter: the "." shortcut's second space, or a space typed where no word ended.
struct StraySpace: Hashable {
    var tap: Tap
    var swallowed: String
    var restored: String
    var counted: Bool
}

/// The taps of the word being typed, the taps backspace erased (by position), and erased taps labeled by the letter
/// retyped over them; and the taps before the word in the same run, when a key that's no part of a word was hit right
/// after a word's letters ("great@"): those letters' taps and that key's, which may have been the space.
struct WordTaps: Hashable {
    var letters: [Tap] = []
    var erased: [Int: Tap] = [:]
    var retyped: [TapSample] = []
    var before: [Tap] = []

    /// A key that's no part of a word: it goes on a run right after a word's letters, and ends one anywhere else.
    mutating func part(at tap: Tap) {
        before = letters.isEmpty ? [] : before + letters + [tap]
        letters = []
        erased = [:]
    }

    mutating func add(_ tap: Tap, for letter: String, on grid: KeyGrid?) {
        if let erased = erased.removeValue(forKey: letters.count), let grid,
            grid.reaches(grid.key(holding: letter) ?? letter, x: erased.x, y: erased.y)
        {
            retyped.append(TapSample(tap: erased, intended: letter))
        }
        letters.append(tap)
    }

    /// Ours: the keys moved, and every tap with its key. One whose key is gone takes the others with it: a word has all its taps or none.
    mutating func move(_ moved: (Tap) -> Tap?) {
        let (letters, before) = (self.letters.compactMap(moved), self.before.compactMap(moved))
        guard letters.count == self.letters.count, before.count == self.before.count else {
            self = WordTaps()
            return
        }
        (self.letters, self.before, erased) = (letters, before, erased.compactMapValues(moved))
        retyped = retyped.compactMap { sample in moved(sample.tap).map { TapSample(tap: $0, intended: sample.intended) } }
    }

    mutating func eraseLast() -> Bool {
        if letters.isEmpty, before.popLast() != nil {
            let word = before.lastIndex { !$0.key.allSatisfy(Words.isWordCharacter) }.map { $0 + 1 } ?? 0
            letters = Array(before[word...])
            before.removeSubrange(word...)
            return true
        }
        guard let tap = letters.popLast() else { return false }
        erased[letters.count] = tap
        return true
    }
}

/// A committed word whose taps become labels once you move on without changing it.
struct PendingWord {
    var word: String
    var typed: String
    var taps: [Tap]
    var retyped: [TapSample]
    var ending: Tap?

    /// Changed from iikb: letters typed in the wrong order each teach their own key, and a tap more than a key and a half
    /// from its letter was a wrong letter, not a miss, so it teaches nothing. Paired by place alone, "wrold" → "world"
    /// taught that r is tapped where o is, and the next "test" became "year". A digit in place of a letter teaches nothing either.
    func samples(on grid: KeyGrid) -> [TapSample] {
        var letters = word.lowercased().map(String.init)
        if letters.count == taps.count {
            for i in letters.indices.dropLast()
            where letters[i] != letters[i + 1] && taps[i].key == grid.key(holding: letters[i + 1])
                && taps[i + 1].key == grid.key(holding: letters[i])
            {
                letters.swapAt(i, i + 1)
            }
        } else {
            letters = []
        }
        let spelled = zip(taps, letters).map { TapSample(tap: $0, intended: $1) }
        return (spelled + retyped + (ending.map { [TapSample(tap: $0, intended: " ")] } ?? [])).filter {
            guard $0.tap.key.first?.isNumber != true, let key = grid.key(holding: $0.intended), let frame = grid.frame(of: key, nearX: $0.tap.x, y: $0.tap.y)
            else { return false }
            let (u, v) = TouchModel.offset(x: $0.tap.x, y: $0.tap.y, in: grid.cell(of: frame))
            return max(abs(u), abs(v)) <= 1.5
        }
    }
}

extension TypingEngine {
    var correcting: Bool { settings.autoCorrection && traits.allowsCorrection }

    /// A word the corrector wrote, with its apostrophes curled where punctuation is smart, as typed ones are. The
    /// corrector reads and writes them straight.
    func written(_ word: String) -> String {
        guard settings.smartPunctuation, traits.smartPunctuation else { return word }
        let apostrophe = settings.languages[0].quotes[3]
        return word.map { $0 == "'" ? apostrophe : String($0) }.joined()
    }

    /// Whether the bar shows suggestions: words where the field and Predictive Text allow them, a snippet's keywords
    /// after the prefix in any field.
    public var showsSuggestions: Bool { suggestions.first?.kind == .snippet || predicts }

    private var predicts: Bool {
        switch traits.kind {
        case .email, .url, .number, .decimal: false
        default: settings.predictiveText
        }
    }

    /// The key a touch means, from the key map made for the text as it is now; without a corrector, the key under it.
    public func key(atX x: Double, y: Double, in grid: KeyGrid) -> (row: Int, key: Int)? {
        keyMap?.key(atX: x, y: y, in: grid) ?? grid.index(atX: x, y: y)
    }

    /// The keys as they're laid out now. Taps are learned per layout, so a new layout first learns the last word you
    /// kept and drops the taps of the word in progress. Ours: when the same keys only move, those move with them, since
    /// they are read against where the keys are.
    public mutating func use(_ grid: KeyGrid) {
        guard let corrector, layer == .letters, !grid.isSame(as: corrector.grid) else { return }
        let logged = begins(.grid(grid))
        defer { if logged { ends() } }
        let old = corrector.grid
        learnPending()
        typing.move { old.moved($0, to: grid) }
        if let tap = stray.flatMap({ old.moved($0.tap, to: grid) }) { stray?.tap = tap } else { stray = nil }
        retyping.forgetTaps()
        corrector.grid = grid
        keyMap = mapForNextTap
    }

    /// The keys as the settings lay them out here; while a panel is open, as the keys type into it.
    public func layout(on device: DeviceClass, screen: Size, showsGlobe: Bool = false) -> LayoutContext {
        LayoutContext(
            device: device, layer: layer, kind: panel == nil ? traits.kind : .text, showsGlobe: showsGlobe,
            screen: screen, settings: settings, region: region)
    }

    /// While a panel is open, the keys are a plain text keyboard whose return closes it.
    public func faces(on device: DeviceClass) -> KeyFaceContext {
        if panel != nil {
            let returnKind: ReturnKind = fill.map { $0.isLast ? .go : .next } ?? .default
            return KeyFaceContext(
                device: device, layer: layer, kind: .text, shift: shift, returnKind: returnKind, returnEnabled: true)
        }
        let returnEnabled = !traits.returnRequiresText || !text.before.isEmpty || !(text.after ?? "").isEmpty
        var faces = KeyFaceContext(
            device: device, layer: layer, kind: traits.kind, shift: shift, returnKind: traits.returnKind,
            returnEnabled: returnEnabled)
        faces.canUndo = canUndo
        faces.canRedo = canRedo
        return faces
    }

    /// A suggestion takes the place of the word the bar is for, and the caret ends after it and one space.
    /// - Returns: false when it is no longer offered.
    @discardableResult
    public mutating func accept(_ suggestion: Suggestion, in document: some TextDocument) -> Bool {
        let logged = begins(.pick(suggestion))
        defer { if logged { ends() } }
        attach(document)
        guard makeSure(of: document) else { return false }
        if defersSuggestions && suggestion.kind != .literal {
            guard !suggestionsAreStale, suggestions.contains(suggestion) else { return false }
        }
        if suggestion.kind == .shortcut { return pickShortcut(suggestion.text, in: document) }
        if suggestion.kind == .literal, pickAsTyped(suggestion.text, in: document) { return true }
        if suggestion.kind == .snippet {
            accept(snippet: suggestion.text, in: document)
            return true
        }
        if case .answer(let replacing) = suggestion.kind {
            accept(answer: suggestion.text, replacing: replacing, in: document)
            return true
        }
        let text = self.text.before
        let (word, tail) = suggested
        guard text[..<word.startIndex] == suggestionsBefore else { return false }
        let (wasFinished, wentBack, replaced) = (isFinished(word + tail), !isTyping, original(of: word + tail))
        var context = self.text.context(before: word, in: text)
        let whole = suggestion.kind == .revert ? String(word) : reachEnd(of: word, tail: tail, in: document)
        var chosen = suggestion.text
        let undo = revert
        revert = nil
        switch suggestion.kind {
        case .revert:
            guard let undo, undo.isOffered(before: text),
                self.text.owned >= undo.replacement.count + undo.suffix.count
            else { return false }
            write(undo.offeredText, replacing: undo.replacement.count + undo.suffix.count, in: document)
            if let following = undo.following {
                chosen = undo.typedFollowing ?? following
                let head = String(self.text.before.dropLast(chosen.count + 1))
                count(
                    undo.original, after: self.text.context(before: Words.current(in: head), in: head),
                    trailing: chosen.count + 1)
                context = self.text.context(before: Words.current(in: self.text.before), in: self.text.before)
                if let typed = undo.typedFollowing {
                    history.choose(typed, keeping: true, in: learner)
                }
            } else {
                chosen = undo.original
            }
            history.choose(undo.original, over: undo.replacement, keeping: true, in: learner)
            pending?.word = chosen
            tally.undone += 1
            if undo.isRevised { tally.revisedUndone += 1 }
        case .literal, .answer, .correction, .candidate, .snippet, .shortcut:
            if !whole.isEmpty, history.word(endingAt: self.text.owned)?.text == whole {
                pending = nil
            }
            if suggestion.kind == .literal {
                chosen = whole
                history.choose(whole, keeping: true, in: learner)
            } else {
                write(chosen, replacing: whole.count, in: document)
                if whole.contains(where: Words.apostrophes.contains)
                    || chosen.contains(where: Words.apostrophes.contains)
                {
                    history.choose(chosen, over: whole, in: learner)
                }
                tally.picked += 1
                if wasFinished {
                    // What was typed just now is forgotten as it is replaced.
                    if wentBack, let old = retyping.typed(for: replaced, after: context.previous) {
                        learner?.forget(replaced, after: old.previous, earlier: old.earlier)
                    }
                    retyping.replaced = replaced
                    learnReplaced(by: chosen, after: context, isPicked: true)
                    retyping.revise(replaced, after: context.previous, to: chosen)
                    retyping.visited = nil
                } else {
                    note(.picked, typed: whole, became: chosen, before: context.previous, taps: typing.letters)
                    // Finishing a word is no correction of it.
                    if !whole.isEmpty, !chosen.lowercased().hasPrefix(whole.lowercased()) { learner?.recordFix(whole, to: chosen) }
                }
                tally.characters += max(chosen.count - whole.count, 0) + 1
            }
            if let revised = reconsider(before: chosen, in: document) { context = revised }
            hold(chosen, typed: whole)
            tally.words += chosen.split(separator: " ").count
        }
        count(chosen, after: context)
        typing = WordTaps()
        spaceAfterPick(in: document)
        revert?.trailing = " "
        history.close()
        refreshShift()
        suggestionsChanged()
        return true
    }

    /// Ours: a correction goes back to what was typed, and what ended the word stays.
    mutating func takeBack(_ undo: Revert, in document: some TextDocument) {
        if undo.isShortcut { return takeBackShortcut(undo, in: document) }
        guard let trailing = undo.trailing, case let length = undo.replacement.count + undo.suffix.count + trailing.count,
            text.owned >= length
        else { return write("", replacing: 1, in: document) }
        write(undo.offeredText, replacing: length, in: document)
        var last = undo.original
        if let following = undo.following {
            last = undo.typedFollowing ?? following
            let head = String(text.before.dropLast(last.count + undo.between.count))
            count(
                undo.original, after: text.context(before: Words.current(in: head), in: head),
                trailing: last.count + undo.between.count)
            if undo.typedFollowing != nil { keep(last, over: following) }
        }
        let context = text.context(before: Words.current(in: text.before), in: text.before)
        let wasKept = learner?.memory.isKept(undo.original) != false
        keep(undo.original, over: undo.replacement)
        learner?.recordRefusal(of: undo.replacement, for: undo.original)
        retyping.tookBack = Retyping.TakenBack(typed: undo.original, refused: undo.replacement, wasKept: wasKept)
        retyping.revise(undo.replacement, to: undo.original)
        count(last, after: context)
        note(.takenBack, typed: undo.original, became: undo.replacement, before: context.previous, taps: pending?.taps ?? [])
        pending?.word = last
        write(trailing, in: document)
        tally.undone += 1
        if undo.isRevised { tally.revisedUndone += 1 }
        history.close()
    }

    /// An emoji from the suggestion bar: it takes the place of the word the bar is for, or follows the word just typed.
    public mutating func accept(emoji: String, in document: some TextDocument) {
        let logged = begins(.pickEmoji(emoji))
        defer { if logged { ends() } }
        attach(document)
        guard makeSure(of: document) else { return }
        guard !defersSuggestions || !suggestionsAreStale && emojiSuggestions.contains(emoji) else { return }
        let (word, tail) = suggested
        guard text.before[..<word.startIndex] == suggestionsBefore else { return }
        if !traits.isPrivate { emojiHistory.use(emoji) }
        tally.emoji += 1
        learnPending()
        revert = nil
        typing = WordTaps()
        write(emoji, replacing: reachEnd(of: word, tail: tail, in: document).count, in: document)
        spaceAfterPick(in: document)
        refreshShift()
        suggestionsChanged()
    }

    /// Steps over the space after a word picked from the bar, or types one.
    mutating func spaceAfterPick(in document: some TextDocument) {
        if text.after?.first == " " {
            moveCaret(by: 1, in: document)
            lastSpace = nil
        } else {
            write(" ", in: document)
            lastSpace = .picked
        }
    }

    /// Whether a selection is short words and spaces the bar can read again, if anything is selected.
    private func isWords(_ selected: String) -> Bool {
        selected.isEmpty
            || selected.count <= TextState.window && selected.contains(where: Words.isWordCharacter)
                && selected.allSatisfy { Words.isWordCharacter($0) || $0 == " " }
    }

    /// Whether the keyboard typed the word before the caret, or the space before it, rather than you went back there.
    var isTyping: Bool { text.owned >= max(Words.current(in: text.before).count, 1) }

    /// Whether the word at the caret was finished before, and somebody went back to it.
    private func isFinished(_ word: some StringProtocol) -> Bool {
        !word.isEmpty && (!isTyping || history.word(endingAt: text.owned)?.text == String(word))
    }

    /// The word a tap on the bar replaces: the word before the caret, then the selection and the rest of its word, or the
    /// rest of a word you went back into, but not a word the caret is in front of or you're typing a new word in front of.
    var suggested: (word: Substring, tail: String) {
        let word = Words.current(in: text.before)
        guard !isTyping, !word.isEmpty || !text.selected.isEmpty else { return (word, "") }
        return (word, text.selected + (text.after ?? "").prefix(while: Words.isWordCharacter))
    }

    /// Puts the caret at the end of the word the bar is for, typing the selection over itself, and returns the word.
    private mutating func reachEnd(of word: Substring, tail: String, in document: some TextDocument) -> String {
        let selected = text.selected
        if !selected.isEmpty { write(selected, in: document) }
        if tail.count > selected.count { moveCaret(by: tail.count - selected.count, in: document) }
        return String(word) + tail
    }

    /// Marks the suggestions out of date: ranks them now, or leaves them for a `SuggestionJob`. The key map is made now
    /// either way, since the next touch reads it.
    public mutating func suggestionsChanged() {
        revision = SuggestionRevision()
        if traits.isPrivate { corrector?.forgetContext() }
        if defersSuggestions { suggestionsAreStale = true } else { refreshSuggestions() }
        keyMap = mapForNextTap
    }

    private var mapForNextTap: KeyMap? {
        var map = corrector?.keyMap(after: wordForKeys)
        // Ours.
        if layer != .letters, !isDeleting, traits.allowsCorrection, let sign = text.before.last, ",;:.!?".contains(sign), text.before.dropLast().last?.isLetter == true {
            map?.sign = String(sign)
        }
        // Whoever deletes goes on deleting, and after a correction delete takes it back.
        if layer == .letters, !isDeleting, revert?.isCommitted(before: text.before) != true {
            map?.edges = (KeyMap.edgeOdds.delete, wordForKeys?.isEmpty == false ? KeyMap.edgeOdds.shift : KeyMap.edgeOdds.shiftFirst)
        }
        return map
    }

    /// The word the next key goes on, or nil where words aren't expected.
    private var wordForKeys: String? {
        guard layer == .letters else { return nil }
        if panel != nil { return String(Words.current(in: query)) }
        let word = Words.current(in: text.before)
        return traits.allowsCorrection
            && (word.isEmpty || Words.isCorrectable(word, in: text.before) && !word.contains(where: \.isNumber))
            ? String(word) : nil
    }

    /// The ranking behind stale suggestions, packed to run on another thread. Only a lexicon ranks off the main thread.
    public func suggestionJob() -> SuggestionJob? {
        guard suggestionsAreStale, let corrector, corrector.lexicon != nil else { return nil }
        var copy = self
        copy.log = nil
        copy.corrector = corrector.snapshot()
        copy.corrector?.sentence = corrector.sentence
        return SuggestionJob(engine: copy, since: corrector.sentence?.timesForgotten)
    }

    /// Ours: what a space now would have the sentence model weigh, packed for another thread. A space never waits for an answer that is
    /// there already. Nil when the model has nothing to look at again.
    fileprivate func rereading(since: Int?) -> Rereading? {
        guard correcting, panel == nil, let corrector, let sentence = corrector.sentence else { return nil }
        let word = Words.current(in: text.before)
        guard !word.isEmpty, text.owned > word.count, history.word(endingAt: text.owned - word.count - 1)?.readings != nil
        else { return nil }
        var copy = self
        copy.log = nil
        copy.corrector = corrector.snapshot()
        copy.corrector?.sentence = sentence
        return Rereading(engine: copy, since: since)
    }

    public mutating func finish(_ job: SuggestionJob) {
        guard job.engine.revision === revision, let snapshot = job.engine.corrector,
            corrector?.adopt(snapshot) == true
        else { return }
        let logged = begins(.ranked)
        defer { if logged { ends() } }
        suggestions = job.engine.suggestions
        emojiSuggestions = job.engine.emojiSuggestions
        suggestionsBefore = job.engine.suggestionsBefore
        suggestionsAreStale = false
    }

    mutating func commitWord(in document: some TextDocument, ending: Tap? = nil, hyphened: Bool = false) {
        let stray = self.stray
        defer {
            typing = WordTaps()
            self.stray = nil
        }
        guard let corrector, !self.text.isWordGiven else { return }
        let text = self.text.before
        let word = Words.current(in: text)
        guard !word.isEmpty else { return }
        findReplaced(by: word)
        if let counted = history.word(endingAt: self.text.owned), text.hasSuffix(counted.text) {
            if pending == nil { hold(counted.text, typed: String(word), ending: ending) }
            return
        }
        if let run = typedRun(in: text),
            let words = corrector.spaced(run, context: String(text.dropLast(run.text.count)), correcting: correcting)
                .map(written)
        {
            let typed = String(text.suffix(run.text.count))
            write(words, replacing: typed.count, in: document)
            revert = Revert(original: typed, replacement: words)
            changed(typed, to: words)
            typing.letters = run.taps
            tally.corrected += 1
            note(.corrected, typed: typed, became: words, before: run.previous, taps: run.taps)
            return settle(words, typed: typed, after: (run.previous, nil), ending: ending)
        }
        var final = String(word)
        var typedText = final
        let known = self.text
        var context = known.context(before: word, in: text)
        let owned = self.text.owned
        guard owned >= word.count, Words.isCorrectable(word, in: text), swipedWord == nil, calculation == nil else {
            return settle(final, typed: final, after: context, ending: ending)
        }
        let typed = TypedWord(final, taps: typing.letters, previous: context.previous)
        // Typed again after we changed it: it is meant.
        if insists(on: final) { return settle(final, typed: final, after: context, ending: ending) }
        guard correcting else {
            if traits.allowsCorrection, !correctsOnlyWhenAsked,
                let words = corrector.spacedOut(typed, context: String(text.dropLast(word.count))).map(written)
            {
                write(words, replacing: word.count, in: document)
                revert = Revert(original: final, replacement: words)
                final = words
                tally.corrected += 1
            }
            return settle(final, typed: typedText, after: context, ending: ending)
        }
        var beforeWord = String(text[..<word.startIndex])
        if let stray, owned >= word.count + stray.swallowed.count, text.dropLast(word.count).hasSuffix(stray.swallowed),
            case let head = String(text.dropLast(word.count + stray.swallowed.count)),
            case let before = Words.current(in: head).lowercased(),
            let joined = corrector.joined(
                nil, space: stray.tap, TypedWord(final.lowercased(), taps: typing.letters, previous: before)
            ).map(written)
        {
            write(stray.restored + joined, replacing: word.count + stray.swallowed.count, in: document)
            revert = Revert(original: stray.swallowed + final, replacement: stray.restored + joined)
            if stray.counted { learner?.changeMemory { $0.unrecordSpaceAfterSpace(keepingKey: true) } }
            typing.letters = [stray.tap] + typing.letters
            final = joined
            typedText = joined
            let first = Words.current(in: head)
            context = known.given.holds(first.count, endingBack: text.count - head.count) ? (nil, nil) : (before, known.context(before: first, in: head).previous)
            tally.corrected += 1
        } else if let pending, owned >= pending.word.count + 1 + word.count,
            let join = join(typed, after: pending, in: text)
        {
            write(join.word, replacing: pending.word.count + 1 + word.count, in: document)
            revert = Revert(original: "\(pending.word) \(final)", replacement: join.word)
            typing.letters = pending.taps + [join.space] + typing.letters
            self.pending = nil
            final = join.word
            typedText = join.word
            context = join.context
            tally.words -= 1
            tally.corrected += 1
        } else if let correction = corrector.correction(
            for: typed, context: withHyphen(beforeWord, before: typed) ?? withHyphenOfModel(beforeWord, before: typed) ?? beforeWord,
            hyphened: hyphened
        ).map(written),
            correction.lowercased() != retyping.replaced?.lowercased()
        {
            write(correction, replacing: word.count, in: document)
            revert = Revert(original: final, replacement: correction)
            final = correction
            tally.corrected += 1
        }
        if let revert {
            changed(revert.original, to: revert.replacement)
            note(
                .corrected, typed: revert.original, became: revert.replacement, before: context.previous, taps: typing.letters)
        }
        // Read before the word before is looked at again, with the text as it stood, as in training.
        let readings = typedText == String(word) ? corrector.sentenceReadings(for: typed, after: beforeWord) : nil
        if let revised = reconsider(before: final, in: document) {
            context = revised
            beforeWord = String(self.text.before.dropLast(final.count))
        }
        let apostrophe = corrector.apostrophe(for: typed.text, written: final, after: beforeWord)
        let secondLook = corrector.secondLook(at: typed, written: Words.plain(final), after: beforeWord, hyphened: hyphened)
        settle(
            final, typed: typedText, after: context, ending: ending, apostrophe: apostrophe, secondLook: secondLook,
            readings: readings)
    }

    /// Ours: the text before a word, with the hyphen that the word before it left out, when this one says so. "dus" would become "duș"
    /// after "sau", and "sau" could no longer become "s-au".
    private func withHyphen(_ before: String, before typed: TypedWord) -> String? {
        guard before.last == " ", let first = history.word(endingAt: text.owned - typed.text.count - 1), let look = first.secondLook,
            before.dropLast().hasSuffix(first.text), let word = corrector?.hyphenated(look, before: typed)
        else { return nil }
        return before.dropLast(first.text.count + 1) + word + " "
    }

    /// The same, asked of the sentence model, which takes longer: only at the space, and only when a hyphen may be missing.
    private mutating func withHyphenOfModel(_ before: String, before typed: TypedWord) -> String? {
        guard Corrector.tuning["sentenceHyphens"] > 0, before.last == " ",
            let first = history.word(endingAt: text.owned - typed.text.count - 1), before.dropLast().hasSuffix(first.text),
            let look = first.readings, look.readings.contains(where: { $0.word.contains("-") }), text.before == before + typed.text,
            let word = chosen(for: first, look, trailing: typed.text.count + 1, isAsked: false), word.contains("-")
        else { return nil }
        return before.dropLast(first.text.count + 1) + word + " "
    }

    /// What the sentence model prefers for a word before the caret.
    /// - Parameter trailing: how much stands after it.
    /// - Parameter keeps: whether to say so when it is sure that no hyphen is missing.
    /// - Parameter isAsked: false when it will be asked again about this word, to count it once.
    private mutating func chosen(
        for first: EditHistory.Word, _ look: Corrector.SentenceLook, trailing: Int, keeps: Bool = false, isAsked: Bool = true
    ) -> String? {
        let before = text.before
        let head = before.dropLast(trailing + first.text.count)
        let start = head.lastIndex(where: { ".!?…\n".contains($0) }).map { before.index(after: $0) } ?? before.startIndex
        // A text of its own before any place in it is taken: a place in `before` is another one here. The model knows straight
        // apostrophes.
        let sentence = Words.plain(String(before[start...].drop(while: { $0 == " " })))
        let wordEnd = sentence.index(sentence.endIndex, offsetBy: -trailing)
        let wordStart = sentence.index(wordEnd, offsetBy: -first.text.count)
        // It reads no capitals: one inside a sentence is likely a name, and stays.
        guard wordStart == sentence.startIndex || first.text.first?.isUppercase != true else { return nil }
        let (began, ahead) = (ContinuousClock.now, corrector?.sentence?.foundAhead)
        defer { if let sentence = corrector?.sentence { tally.reread(in: .now - began, isAhead: sentence.foundAhead != ahead, counts: isAsked) } }
        return corrector?.sentenceChoice(look, written: first.text, at: wordStart..<wordEnd, in: sentence, keeps: keeps)
    }

    private mutating func reconsider(before following: String, in document: some TextDocument)
        -> (previous: String?, earlier: String?)?
    {
        let trailing = following.count + 1
        guard correcting, var first = history.word(endingAt: text.owned - trailing),
            first.secondLook != nil || first.readings != nil
                || first.apostrophe != nil && first.apostrophe?.network === corrector?.network,
            first.end >= first.text.count, let between = text.before.dropLast(following.count).last,
            between == " " || between == "-" && first.secondLook != nil,
            text.before.hasSuffix(first.text + String(between) + following)
        else { return nil }
        // Ours: the sentence model reads the whole sentence so far; when it isn't sure, the pairs look as before.
        // A hyphen that was left out comes first where the model has never seen one missing.
        var chosen: String?
        let looked = first.secondLook?.reconsider(before: following, hyphened: between == "-")
        if looked?.contains("-") != true || Corrector.tuning["sentenceHyphens"] > 1, let look = first.readings, between == " " {
            chosen = self.chosen(for: first, look, trailing: trailing, keeps: looked?.contains("-") == true)
        }
        let revised = written(
            chosen ?? looked ?? first.apostrophe?.reconsider(before: following) ?? first.text)
        guard revised != first.text else { return nil }
        let original = first.text
        let typed = changes.last { $0.end == first.end && $0.replacement == original }?.original
        let later = changes.filter { $0.end > first.end }
        write(revised + String(between) + following, replacing: original.count + trailing, in: document)
        first.text = revised
        first.secondLook = nil
        first.readings = nil
        first.end = text.owned - trailing
        changed(original, to: revised, trailing: trailing, typed: typed, isRevised: chosen != nil)
        for var change in later {
            change.end += revised.count - original.count
            changes.append(change)
        }
        retyping.revise(original, to: revised)
        history.count(first, in: learner)
        pending?.word = revised
        revert = Revert(
            original: original, replacement: revised, following: following, typedFollowing: revert?.original,
            between: String(between), isRevised: chosen != nil)
        tally.corrected += 1
        if chosen != nil { tally.revised += 1 }
        note(.revised, typed: original, became: revised, before: first.previous)
        return (Words.plain(revised).lowercased(), first.previous)
    }

    /// The word in progress with what its taps typed before it in the same run ("great@day"), when the keyboard typed
    /// all of it where a word can start and each tap typed its character. Which key a tap meant is read with
    /// Auto-Correction off too, as letters are.
    private func typedRun(in text: String) -> TypedWord? {
        let taps = typing.before + typing.letters
        guard traits.allowsCorrection, correcting || !correctsOnlyWhenAsked, !typing.before.isEmpty, self.text.owned >= taps.count, text.count >= taps.count
        else {
            return nil
        }
        let run = text.suffix(taps.count)
        guard Words.isCorrectable(run, in: text),
            zip(run, taps).allSatisfy({ Words.plain(String($0)).lowercased() == $1.key.lowercased() })
        else { return nil }
        return TypedWord(String(run), taps: taps, previous: self.text.context(before: run, in: text).previous)
    }

    /// You left the word in progress as it stands, by sending it or putting the keyboard away, so it's kept as typed.
    mutating func keepWord(in text: TextState) {
        let word = Words.current(in: text.before)
        if !word.isEmpty, text.owned >= word.count, history.word(endingAt: text.owned) == nil, !text.isWordGiven {
            settle(String(word), typed: String(word), after: text.context(before: word, in: text.before), ending: nil)
        }
        learnPending()
    }

    mutating func count(
        _ word: String, after context: (previous: String?, earlier: String?), trailing: Int = 0,
        apostrophe: Corrector.Apostrophe? = nil, secondLook: Corrector.SecondLook? = nil,
        readings: Corrector.SentenceLook? = nil
    ) {
        guard let corrector, !word.contains(" ") else { return }
        history.count(
            EditHistory.Word(
                text: word, end: text.owned - trailing, previous: context.previous,
                earlier: context.earlier, app: corrector.app, apostrophe: apostrophe, secondLook: secondLook,
                readings: readings), in: learner)
    }

    private mutating func settle(
        _ word: String, typed: String, after context: (previous: String?, earlier: String?), ending: Tap?,
        apostrophe: Corrector.Apostrophe? = nil, secondLook: Corrector.SecondLook? = nil,
        readings: Corrector.SentenceLook? = nil
    ) {
        count(word, after: context, apostrophe: apostrophe, secondLook: secondLook, readings: readings)
        if let learner, learner.pairs != nil { learner.recordLanguage(after: text.before) }
        if let learner, learner.pairs != nil, learner.isAccented(word) {
            learner.recordAccents(held: learner.isAccented(typed))
        }
        tally.words += word.split(separator: " ").count
        learnReplaced(by: word, after: context)
        if learner != nil {
            retyping.finish(
                Retyping.Finished(
                    typed: typed, word: word, previous: context.previous, earlier: context.earlier, taps: typing.letters))
        }
        hold(word, typed: typed, ending: ending)
    }

    /// Ranks what a space would check now, whether this word and the last were one ("a out" → "about"), so the
    /// rankings are cached by the time the space comes.
    func rankJoin() {
        guard correcting, let pending else { return }
        let text = self.text.before
        let word = Words.current(in: text)
        guard !word.isEmpty, Words.isCorrectable(word, in: text) else { return }
        _ = join(
            TypedWord(String(word), taps: typing.letters, previous: self.text.context(before: word, in: text).previous),
            after: pending, in: text)
    }

    /// Whether the space between the last word and this one was really a letter you missed ("a out" → "about").
    private func join(_ typed: TypedWord, after pending: PendingWord, in text: String) -> (
        word: String, space: Tap, context: (previous: String?, earlier: String?)
    )? {
        guard let corrector, let space = pending.ending, pending.taps.count == pending.typed.count else { return nil }
        let head = String(text.dropLast(typed.text.count))
        guard head.hasSuffix(pending.word + " ") else { return nil }
        let firstText = Words.current(in: String(head.dropLast()))
        guard firstText == pending.word[...] else { return nil }
        let firstHead = String(head.dropLast())
        let context = self.text.context(before: Words.current(in: firstHead), in: firstHead)
        let first = TypedWord(pending.typed, taps: pending.taps, previous: context.previous)
        guard
            let joined = corrector.joined(
                first, space: space, TypedWord(typed.text, taps: typed.taps, previous: pending.word.lowercased()),
                context: String(head.dropLast(pending.word.count + 1)))
        else { return nil }
        return (written(Words.matchCase(joined, to: Substring(pending.typed))), space, context)
    }

    /// A second space right after a word: whether the first one was really the word's last letter ("jo" → "job").
    mutating func joinBack(space: Tap, in document: some TextDocument) -> Bool {
        guard correcting, let corrector, let pending, let end = pending.ending,
            pending.taps.count == pending.typed.count,
            self.text.owned >= pending.word.count + 1
        else { return false }
        let text = self.text.before
        let head = String(text.dropLast())
        guard text.hasSuffix(pending.word + " "), Words.current(in: head) == pending.word[...] else { return false }
        let context = self.text.context(before: Words.current(in: head), in: head)
        guard
            let joined = corrector.joined(
                TypedWord(pending.typed, taps: pending.taps, previous: context.previous), space: end, nil)
        else { return false }
        let word = written(Words.matchCase(joined, to: Substring(pending.typed)))
        write(word + " ", replacing: pending.word.count + 1, in: document)
        let period = settings.periodShortcut && traits.smartPunctuation && Self.endsSentenceable(text)
        revert = Revert(original: pending.typed + (period ? "." : " "), replacement: word, trailing: " ")
        count(word, after: context, trailing: 1)
        learner?.changeMemory { $0.unrecordSpaceAfterSpace(keepingKey: false) }
        tally.corrected += 1
        self.pending = PendingWord(
            word: word, typed: word, taps: pending.taps + [end], retyped: pending.retyped, ending: space)
        return true
    }

    private mutating func hold(_ word: String, typed: String, ending: Tap? = nil) {
        learnPending()
        pending = PendingWord(word: word, typed: typed, taps: typing.letters, retyped: typing.retyped, ending: ending)
    }

    mutating func learnPending() {
        if let pending, let learner {
            learner.learn(pending.samples(on: learner.grid))
            learner.recordKept(pending.word, for: pending.typed)
        }
        pending = nil
    }

    mutating func recordTap(_ tap: Tap, for letter: String) {
        if let pending, text.before.hasSuffix(pending.word) { self.pending = nil }
        typing.add(tap, for: letter, on: corrector?.grid)
    }

    /// A delete that took no letter of the word in progress may have gone back into the word before it: that word is in
    /// progress again (its taps come back to be erased and retyped), or broken, and either way no longer kept.
    mutating func eraseTap() {
        guard !typing.eraseLast(), let pending else { return }
        let current = Words.current(in: text.before)
        let inProgress = current == pending.word[...]
        guard
            inProgress
                || !Substring(text.before).dropLast(while: { !Words.isWordCharacter($0) }).hasSuffix(pending.word)
        else { return }
        if inProgress, pending.taps.count == pending.word.count {
            typing.letters = pending.taps
            typing.retyped = pending.retyped
            if let ending = pending.ending { typing.erased[typing.letters.count] = ending }
        }
        self.pending = nil
    }

    /// The word suggestions, or the answer to a calculation the caret ends, alone; then the word ends as typed
    /// (`commitWord`), since the bar shows no correction.
    mutating func refreshSuggestions() {
        refreshWordSuggestions()
        guard panel == nil, showsSuggestions, text.selected.isEmpty, let calculation else { return }
        suggestions = [calculation]
        emojiSuggestions = []
    }

    /// For a word of ours that somebody went back to: what was typed there, and the likeliest other reading of its taps.
    private func insteadOf(_ word: String, after previous: String?) -> [Suggestion]? {
        guard let corrector, let old = retyping.typed(for: word, after: previous), old.typed.lowercased() != word.lowercased()
        else { return nil }
        let first = TypedWord(old.typed, taps: old.taps, previous: previous)
        let others = corrector.readings(of: first, after: suggestionsBefore).map { Words.matchCase($0.word, to: old.typed[...]) }
        let known = [word, old.typed].map { Words.plain($0.lowercased()) }
        let other = others.first { !known.contains(Words.plain($0.lowercased())) && corrector.mayOffer($0) }
        return [Suggestion(word, .literal), Suggestion(old.typed, .candidate)] + (other.map { [Suggestion($0, .candidate)] } ?? [])
    }

    private mutating func refreshWordSuggestions() {
        suggestionsAreStale = false
        emojiSuggestions = []
        guard panel == nil else {
            suggestions = []
            return
        }
        let text = self.text.before
        let (word, tail) = suggested
        suggestions = snippetSuggestions
        guard suggestions.isEmpty else { return }
        guard predicts, isWords(self.text.selected) else {
            suggestions = []
            return
        }
        suggestionsBefore = String(text[..<word.startIndex])
        let whole = word + (self.text.selected.isEmpty ? "" : tail)
        let named = whole.isEmpty && text.hasSuffix(" ") ? Words.current(in: String(text.dropLast())) : whole
        emojiSuggestions = emojiCatalog?.suggestions(for: String(named), history: emojiHistory, limit: 30) ?? []
        if let swiped = swipedWord {
            suggestions = swiped.alternatives
            return
        }
        if tail.isEmpty, let shortcut = waitingShortcut {
            suggestions = [Suggestion(shortcut.typed, .literal), Suggestion(shortcut.text, .shortcut)]
            return
        }
        // Ours: "compania" for the "com" of an address would only spoil it.
        if self.text.given.holds(whole.count, endingBack: -tail.count) {
            (suggestions, emojiSuggestions) = ([], [])
            return
        }
        guard let corrector else {
            suggestions = []
            return
        }
        let typed = TypedWord(
            String(whole), taps: tail.isEmpty ? typing.letters : [], previous: self.text.context(before: word, in: text).previous)
        // As the space reads it, or the bar would mark another word than the one that is written.
        let context = isTyping ? withHyphen(suggestionsBefore, before: typed) ?? suggestionsBefore : suggestionsBefore
        defer { suggestions = suggestions.map { Suggestion(written($0.text), $0.kind) } }
        if let revert, revert.isOffered(before: text) {
            let completions = corrector.suggestions(for: typed, correcting: false, guessing: false).dropFirst()
            suggestions = [Suggestion(revert.offeredText, .revert)] + completions
        } else if whole.isEmpty {
            let context = Words.context(before: word, in: text)
            suggestions = corrector.predictions(after: context.previous, earlier: context.earlier, context: text).map {
                prediction in
                var prediction = prediction
                switch shift {
                case .off: break
                case .on: prediction.text = prediction.text.prefix(1).uppercased() + prediction.text.dropFirst()
                case .locked: prediction.text = prediction.text.uppercased()
                }
                return prediction
            }
        } else {
            let line = suggestionsBefore + whole
            let correcting = traits.allowsCorrection && Words.isCorrectable(Words.current(in: line), in: line)
            suggestions = corrector.suggestions(
                for: typed, context: context, correcting: correcting,
                applying: settings.autoCorrection && isTyping, guessing: true)
            if correcting, isFinished(word + tail), let again = insteadOf(word + tail, after: typed.previous) { suggestions = again }
        }
    }
}

final class SuggestionRevision: Sendable {}

/// A copy of the engine with a corrector of its own: nothing else references it, so it may rank on any thread.
public struct SuggestionJob: @unchecked Sendable {
    fileprivate var engine: TypingEngine
    fileprivate let since: Int?

    public mutating func run() {
        engine.refreshSuggestions()
        engine.rankJoin()
    }

    /// After `run`: the sentence model's part, which takes longer and which no suggestion waits for.
    public func rereading() -> Rereading? { engine.rereading(since: since) }
}

/// Ours: a space typed into a copy of the engine and of the text. Only the sentence model's answer is kept, by the model.
public struct Rereading: @unchecked Sendable {
    fileprivate var engine: TypingEngine
    /// How often the model had been told to forget when the text was copied. A field that was left since leaves no answer.
    fileprivate let since: Int?

    private final class Copy: TextDocument {
        var textBeforeInput: String? { nil }
        var textAfterInput: String? { nil }
        func insert(_ text: String) {}
        func deleteBackward(_ count: Int) {}
        func moveCursor(by offset: Int) {}
    }

    public mutating func run() {
        guard let model = engine.corrector?.sentence, model.timesForgotten == since else { return }
        engine.commitWord(in: Copy())
        if model.timesForgotten != since { model.forget() }
    }
}
