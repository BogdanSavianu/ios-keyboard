public struct TypingEngine {
    public internal(set) var layer: KeyboardLayer = .letters
    public private(set) var shift: ShiftState = .off
    public var emojiHistory = EmojiHistory()
    /// Finds emoji for the word in the suggestion bar.
    public var emojiCatalog: EmojiCatalog?
    /// The panel open over the bar, `.form` while a fill is open, and what its field holds.
    public var panel: Panel? { fill != nil ? .form : opened }
    public internal(set) var query = ""
    /// The panel opened from a key, the bar or the menu, which a fill opens over.
    var opened: Panel?
    /// The fields the keys type into before a snippet or quicklink goes in, or a new snippet is kept.
    public internal(set) var fill: Fill?
    /// What a fill finished asks of the keyboard (`takeFinished`).
    var finished: Fill.Finished?
    /// Your snippets, whose keywords the engine expands as you type them (`KeyboardSettings.snippetExpansion`) and the bar
    /// offers after the prefix.
    public var snippets: [Snippet] = []
    /// Ours: what longer texts take the place of.
    var shortcuts = Shortcuts()
    /// Ours: the space of a word from the bar just went behind a sign.
    var movedSpace = false
    public private(set) var traits: InputTraits
    public internal(set) var suggestions: [Suggestion] = []
    /// Emoji for the word being typed, or the one just typed, which take the bar's last slot.
    public internal(set) var emojiSuggestions: [String] = []
    /// Leaves `suggestions` stale after each change, for a `SuggestionJob` to rank off the keystroke's path.
    public var defersSuggestions = false
    /// Ours: delete right after a correction brings back what was typed, instead of offering it.
    public var undoesWithDelete = false
    /// Ours: what comes before a number's fraction, whatever the languages are.
    public var ownDecimalMark: Character?
    /// Ours: with Auto-Correction off, no letter near the space bar is read as a space either.
    public var correctsOnlyWhenAsked = false
    /// Ours: the time in seconds. With it, nothing is replaced while the app shows another text than we think.
    public var clock: (@Sendable () -> Double)?
    /// How long an app may show another text before that one counts.
    static let patience = 0.5
    var replacement: Replacement?
    /// Ours: whether `takeOutcomes` has anything to give.
    public var keepsOutcomes = false { didSet { if !keepsOutcomes { outcomes = [] } } }
    var outcomes: [Outcome] = []
    var retyping = Retyping()
    public internal(set) var suggestionsAreStale = false
    /// Which key a touch means, made for the text as it is after every change.
    public internal(set) var keyMap: KeyMap?
    /// The text before the word the suggestions were ranked for: a tap on one replaces only that word.
    var suggestionsBefore = ""
    var revision = SuggestionRevision()
    public var settings = KeyboardSettings() {
        didSet {
            guard settings != oldValue else { return }
            if settings.autoCapitalization != oldValue.autoCapitalization, text.isKnown { refreshShift() }
            suggestionsChanged()
        }
    }
    public var corrector: Corrector?
    var learner: Corrector? { traits.isPrivate ? nil : corrector }
    /// Where the device is set to be, for the currency key and the period's web endings; the platform sets it.
    public var region = Region()
    /// The bundle ID of the app the keyboard is typing in (`changeApp`); nil when it can't tell.
    public private(set) var app: String?
    public var swipeModel: Swipe?
    var ownedWords: (words: Set<String>, lexicon: Lexicon)?
    var swiped: Swiped?
    var takenBack: TakenBack?
    public var copied: Copied?
    /// How the field wraps its text, where the keyboard knows it (`MeasuredField`): up and down then move by line, and
    /// by sentence where it doesn't.
    public var lineLayout: (any LineLayout)?
    private var lineGoal: LineGoal?
    /// Which way the last move up or down stepped past the text the host showed: once the host shows it, the caret
    /// goes on to the nearest stop (`Sentences`).
    private var crossing: Int?
    /// The one copy of the text the engine reads. The keyboard's edits reach it through `write` and `moveCursor`, the
    /// host's reports through `documentChanged`.
    public internal(set) var text = TextState()
    /// What the keyboard wrote here, for the undo and redo keys.
    var history = EditHistory()
    public var canUndo: Bool { history.canUndo }
    public var canRedo: Bool { history.canRedo }
    /// What your typing did so far, as counts, for the app's stats.
    public internal(set) var tally = TypingTally()
    /// The dictations typed into this field, followed until it's sent or left.
    private var draft: DictationDraft?
    /// The draft as it was before the return the keyboard just typed: a field emptied right after it was sent by it, as in
    /// a messaging app, so the return isn't part of what the dictations became.
    private var beforeReturn: DictationDraft?
    /// What dictations became once their field was sent or left, for the keyboard to keep (`takeDictations`).
    private var dictations: [DictationDraft.Outcome] = []

    /// The space just before the caret, if the keyboard just put it there: one you typed, or one a pick from the bar
    /// added after its word, which punctuation typed next goes before and a space typed next stands for, as on Apple's
    /// keyboard.
    var lastSpace: LastSpace?
    /// The accent an accent key just typed (`Key.isDeadKey`), which the letter typed next takes on, as Apple's do.
    private var accent: String?
    private var shiftHold: ShiftHold?
    /// Delete went down with text in the panel's search, so holding it empties the search and stops there.
    private var deleteHeldInSearch = false
    /// Whether delete is down, so a slide left from it takes words (`slideDelete`).
    private var deleteHeld = false
    /// The slide's text before the caret: what it counts words back from, and what it's left there.
    private var deleteSlide: (origin: String, shown: String)?
    private var sessionEnded = false
    private var replaying = false
    var typing = WordTaps()
    var pending: PendingWord?
    var stray: StraySpace?
    /// Ours: the last key was delete.
    private(set) var isDeleting = false
    var revert: Revert?
    /// Ours: the corrections that still stand, the last one last.
    var changes: [Change] = []
    /// What Text Styles or Change Case last wrote, which the next one rewrites while the text is still as it left it.
    var rewritten: Rewritten?
    public var log: SessionLog?

    private enum ShiftHold { case pressed, typedWhileHeld }
    enum LastSpace { case typed, picked }

    public init(traits: InputTraits = InputTraits()) {
        self.traits = traits
        self.layer = Self.initialLayer(for: traits.kind)
    }

    public mutating func update(_ traits: InputTraits) {
        guard traits != self.traits else { return }
        if self.traits.isPrivate && !traits.isPrivate { leaveField() }
        if traits.isPrivate {
            log = nil
            _ = takeDraft()
        }
        let logged = begins(.traits(traits))
        defer { if logged { ends() } }
        if traits.kind != self.traits.kind { layer = Self.initialLayer(for: traits.kind) }
        self.traits = traits
        if text.isKnown { refreshShift() }
        suggestionsChanged()
    }

    public mutating func perform(_ action: KeyAction, in document: some TextDocument, tap: Tap? = nil) {
        let logged = begins(.action(action, tap: tap))
        defer { if logged { ends() } }
        attach(document)
        isDeleting = action == .delete
        switch action {
        case .shift:
            shift = shift == .off ? .on : .off
            suggestionsChanged()
            return
        case .capsLock:
            shift = shift == .locked ? .off : .locked
            suggestionsChanged()
            return
        case .layer(let target):
            layer = target
            suggestionsChanged()
            return
        case .nextKeyboard, .globeSpacer, .dictate, .dismiss, .emoji, .tool:
            return
        case .undo:
            guard panel == nil, canUndo else { return }
            return replay(
                history.undo(before: text.before, in: learner).map { ($0.removed, $0.inserted.count) }, in: document)
        case .redo:
            guard panel == nil, canRedo else { return }
            return replay(
                history.redo(before: text.before, in: learner).map { ($0.inserted, $0.removed.count) }, in: document)
        case .character, .space, .return, .tab, .delete, .snippetPrefix:
            break
        }
        if fill != nil || panel != nil && (action != .delete || !query.isEmpty) { return search(action, in: document) }
        if panel != nil, deleteHeldInSearch { return }
        tally.keys += 1
        if case .character(let key) = action, key.allSatisfy(Words.isWordCharacter) {} else { makeSure(of: document) }

        let wasSpace = lastSpace == .typed
        let picked = lastSpace == .picked
        let revert = self.revert
        let takenBack = self.takenBack
        self.takenBack = nil
        let movedSpace = self.movedSpace
        self.movedSpace = false
        let accent = self.accent.flatMap { text.owned >= 1 && text.before.hasSuffix($0) ? $0 : nil }
        lastSpace = nil
        self.revert = nil
        self.accent = nil
        if wasSpace, action != .delete { learner?.changeMemory { $0.recordAfterSpace(isSpace: action == .space) } }

        if action != .space, action != .return { noticeVisit() }
        switch action {
        case .character(let key):
            if movedSpace { beginShortcut(with: key, in: document) }
            if replaceShortcut(completedBy: key, in: document) {
                tally.characters += key.count
                if shiftHold != nil { shiftHold = .typedWhileHeld }
                if layer != .letters { layer = .letters }
                break
            }
            var typed = shift.isUppercase && layer == .letters ? key.uppercased() : key
            if let accent, let accented = Accent.compose(accent, typed) {
                write("", replacing: 1, in: document)
                typed = accented
            } else if settings.smartPunctuation, traits.smartPunctuation {
                if typed == "-", text.before.last == "-", text.owned >= 1 {
                    write("", replacing: 1, in: document)
                    typed = "—"
                } else {
                    typed = Self.smartQuote(typed, after: text.before, in: settings.languages[0])
                }
            }
            if Self.wordEnders.contains(typed), expands(.afterDelimiter, trailing: typed, in: document) {
                tally.characters += typed.count
                break
            }
            if endsShortcut(typed) { replaceWaitingShortcut(in: document) }
            // Ours: a hyphen ends a word too, so that "intr-" becomes "într-".
            if Self.wordEnders.contains(typed) || typed == "-" && text.before.last?.isLetter == true {
                // WHY: an address goes on after a period ("john@gmail.com"), so its run stays as typed.
                if typed == "." { typing.before = [] }
                commitWord(in: document, hyphened: typed == "-")
                if picked, text.before.last == " ", text.owned >= 1 {
                    write("", replacing: 1, in: document)
                    typed += " "
                    self.movedSpace = true
                }
            } else if let tap, typed.allSatisfy(Words.isWordCharacter) {
                recordTap(tap, for: typed.lowercased())
            } else if let tap {
                typing.part(at: tap)
            }
            write(typed, in: document)
            tally.characters += typed.count
            self.revert?.trailing = typed
            if layer != .letters, Self.returnsToLetters.contains(key) { layer = .letters }
            if shiftHold != nil { shiftHold = .typedWhileHeld }
            _ = expands(.immediately, trailing: "", in: document)
        case .space:
            if picked, text.before.last == " ", text.owned >= 1 {
                lastSpace = .typed
                break
            } else if wasSpace, let tap, joinBack(space: tap, in: document) {
                lastSpace = .typed
            } else if wasSpace, settings.periodShortcut, traits.smartPunctuation, text.owned >= 1,
                Self.endsSentenceable(text.before)
            {
                write(". ", replacing: 1, in: document)
                stray = tap.map { StraySpace(tap: $0, swallowed: ". ", restored: " ", counted: true) }
            } else if expands(.afterDelimiter, trailing: " ", in: document) {
                if fill == nil, text.owned >= 1 { lastSpace = .typed }
            } else {
                let blank = text.before.last.map(\.isWhitespace) ?? true
                replaceWaitingShortcut(in: document)
                commitWord(in: document, ending: tap)
                write(" ", in: document)
                self.revert?.trailing = " "
                lastSpace = .typed
                if blank, let tap { stray = StraySpace(tap: tap, swallowed: " ", restored: "", counted: wasSpace) }
            }
            tally.characters += 1
            if layer != .letters { layer = .letters }
        case .return:
            if expands(.afterDelimiter, trailing: "\n", in: document) {
                tally.characters += 1
                break
            }
            replaceWaitingShortcut(in: document)
            commitWord(in: document)
            let held = draft
            write("\n", in: document)
            beforeReturn = held
            tally.characters += 1
            self.revert?.trailing = "\n"
        case .tab:
            write("\t", in: document)
            tally.characters += 1
        case .snippetPrefix(let prefix):
            commitWord(in: document)
            let typed = (Words.startsWord(after: text.before.last) ? "" : " ") + prefix
            write(typed, in: document)
            tally.characters += typed.count
            _ = expands(.immediately, trailing: "", in: document)
        case .delete:
            stray = nil
            deleteSlide = nil
            tally.deletes += 1
            if let swiped = swipedWord {
                write("", replacing: swiped.length, in: document)
                let earlier = takenBack.flatMap { $0.end == text.before ? $0.words : nil } ?? []
                self.takenBack = TakenBack(end: text.before, words: earlier.union([swiped.word]))
                break
            }
            let offersRevert = revert?.isCommitted(before: text.before) == true
            // Not after a return: in a chat it sent the message, and the next one is empty.
            if undoesWithDelete, offersRevert, let revert, revert.trailing != "\n" {
                takeBack(revert, in: document)
                break
            }
            write("", replacing: 1, in: document)
            if offersRevert {
                self.revert = revert
                self.revert?.offered = true
            } else {
                eraseTap()
            }
        default:
            break
        }
        if action == .space || action == .return || action == .tab { history.close() }
        refreshShift()
        suggestionsChanged()
    }

    private mutating func accentLetterBefore(in document: some TextDocument) {
        attach(document)
        guard let last = text.before.last, last.isLetter else { return perform(.character("´"), in: document) }
        guard let accented = Accent.before(last), panel == nil else { return perform(.character("’"), in: document) }
        tally.keys += 1
        write(accented, replacing: 1, in: document)
        refreshShift()
        suggestionsChanged()
    }

    /// Finishes the word being typed as a space would, correcting it if it needs to be, without typing anything: what a
    /// message's send button does before it takes the text.
    public mutating func finishWord(in document: some TextDocument) {
        let logged = begins(.finishWord)
        defer { if logged { ends() } }
        attach(document)
        guard panel == nil else { return }
        makeSure(of: document)
        commitWord(in: document)
        history.close()
        suggestionsChanged()
    }

    /// Writes back what an undo or redo gives, as its own step, which typing next doesn't join.
    private mutating func replay(_ edit: (string: String, replacing: Int)?, in document: some TextDocument) {
        guard let edit else { return }
        forgetWord()
        replaying = true
        write(edit.string, replacing: edit.replacing, in: document)
        replaying = false
        // Ours: what came whole did so the second time too, and a shortcut that was brought back is meant.
        text.given.find(before: text.before, after: text.after ?? "", keeps: true)
        keepShortcut()
        refreshShift()
        suggestionsChanged()
    }

    /// Returns false for events the engine ignores, like a letter's touch down: those change nothing to redraw.
    @discardableResult
    public mutating func handle(_ event: KeyboardEvent, in document: some TextDocument) -> Bool {
        let logged = begins(.event(event))
        defer { if logged { ends() } }
        switch event {
        case .down(let key, let tapCount):
            switch key.action {
            case .shift: pressShift(doubleTap: tapCount == 2)
            case .delete:
                // Ours: a held delete comes as one press after another. It began in the search, so it ends there.
                deleteHeldInSearch = panel != nil && (!query.isEmpty || deleteHeld && deleteHeldInSearch)
                let origin = text.selected.isEmpty ? text.before : nil
                perform(key.action, in: document)
                deleteHeld = true
                if panel == nil, text.isKnown { deleteSlide = (origin ?? text.before, text.before) }
            case .capsLock, .layer: perform(key.action, in: document)
            default: return false
            }
        case .up(let key):
            if key.action == .delete {
                deleteHeldInSearch = false
                deleteHeld = false
                deleteSlide = nil
            }
            guard key.action == .shift else { return false }
            releaseShift(in: document)
        case .type(let key, _) where key.accentsLetterBefore:
            accentLetterBefore(in: document)
        case .type(let key, let tap) where key.isDeadKey && Accent.marks[tap.key] != nil:
            perform(.character(tap.key), in: document)
            accent = tap.key
        case .type(let key, let tap):
            perform(key.action == .space ? .space : .character(tap.key), in: document, tap: tap)
        case .swipe(let path):
            return swipe(path, in: document)
        case .slide(let text):
            let layer = self.layer
            perform(.character(text), in: document)
            if self.layer == layer { perform(.layer(.letters), in: document) }
        case .trigger(let key) where key.action == .emoji:
            show(panel == .emoji ? nil : .emoji, in: document)
        case .trigger(let key):
            switch key.action {
            case .return, .tab, .undo, .redo, .snippetPrefix: perform(key.action, in: document)
            default: return false
            }
        case .deleteSlide(let words):
            return slideDelete(words, in: document)
        case .cursor(let offset):
            moveCursor(by: offset, in: document)
        case .cursorLines(let count) where lineLayout != nil:
            moveCursor(lines: count, in: document)
        case .cursorLines(let count):
            moveCursor(sentences: count, in: document)
        case .oneHanded(let hand):
            settings.oneHanded = hand
        case .pick(let hand):
            settings.oneHanded = hand
            perform(.layer(.letters), in: document)
        case .split(let split):
            settings.split = split
            perform(.layer(.letters), in: document)
        case .settings, .nextKeyboard, .keep:
            perform(.layer(.letters), in: document)
        case .panel(let panel):
            show(panel, in: document)
        case .snippet(let snippet):
            type(snippet, replacing: "", trailing: "", in: document)
        case .quicklink(let link, let opening):
            open(link, opening: opening, in: document)
        case .createSnippet:
            createSnippet()
        case .field(let index):
            pick(field: index)
        case .submit:
            submit(in: document)
        case .emoji(let emoji, let base):
            if !traits.isPrivate { emojiHistory.use(emoji, base: base) }
            tally.emoji += 1
            insertWhole(emoji, in: document)
        case .paste(let text):
            paste(text, in: document)
        case .rewrite(let rewrite):
            self.rewrite(rewrite, in: document)
        case .dictated(let heard, let plain, let rawID):
            let id = traits.isPrivate ? nil : rawID
            let lexicon = corrector?.lexicon
            let capitals = settings.dictation(in: app).capitals(in: traits.autocapitalization)
            let traits = traits
            attach(document)
            if id != nil {
                if draft?.isLost == true {
                    draft?.place(before: text.before, selected: text.selected, after: text.after ?? "")
                }
                if draft?.isLost != false {
                    finishDraft(sent: false)
                    draft = DictationDraft(text)
                }
            }
            let words = corrector?.typedWords ?? Vocabulary.Typed()
            var typed = ""
            var before = ""
            insertWhole(in: document) {
                before = $0.before
                let field = $0.before + " " + ($0.after ?? "")
                let heard = Vocabulary().corrected(heard, lexicon: lexicon, field: field, typed: words)
                typed =
                    DictationReading.typed(
                        plain.map { Vocabulary().corrected($0, lexicon: lexicon, field: field, typed: words) } ?? heard,
                        in: traits, after: $0.before)
                    ?? Self.fitted(
                        SpokenNumber.inline(SpokenAddress.inline(heard, lexicon: lexicon)), between: $0.before,
                        and: $0.after, lexicon: lexicon, capitals: capitals)
                return typed
            }
            if let id { draft?.add(id, typed: typed, in: traits, after: before) }
        }
        return true
    }

    /// Writes text or dictation from a keyboard extension into `document`.
    @discardableResult
    public mutating func write(_ write: Write, in document: some TextDocument) -> Bool {
        switch write {
        case .text(let text):
            handle(.paste(text), in: document)
        case .dictated(let heard, let plain, let id):
            handle(.dictated(heard, plain: plain, id: id), in: document)
        }
    }

    public mutating func deleteWord(in document: some TextDocument) {
        let logged = begins(.deleteWord)
        defer { if logged { ends() } }
        if fill != nil || panel != nil && !query.isEmpty {
            query = String(query.dropLast(Self.wordLength(before: query)))
            if let at = fill?.at { fill?.values[at] = query }
            fill?.problem = nil
            return suggestionsChanged()
        }
        if panel != nil, deleteHeldInSearch { return }
        attach(document)
        // How long the word is cannot be known then.
        guard makeSure(of: document) else { return perform(.delete, in: document) }
        deleteSlide = nil
        forgetDeletedWord()
        tally.deletes += 1
        history.close()
        write("", replacing: Self.wordLength(before: text.before), in: document)
        history.close()
        refreshShift()
        suggestionsChanged()
    }

    /// Makes the text before the caret what it was when delete went down, less `words` words, or after delete's repeat,
    /// what it was when the slide began. Returns false only when no slide can run (delete isn't held, a panel is open, the
    /// text isn't known), so delete's repeat stops even on a step that changes nothing. It edits what the slide left as
    /// the engine wrote it, since the host may report a different stretch of the text meanwhile.
    private mutating func slideDelete(_ words: Int, in document: some TextDocument) -> Bool {
        guard deleteHeld, panel == nil, text.isKnown else { return false }
        attach(document)
        let slide = deleteSlide ?? (text.before, text.before)
        var target = slide.origin
        for _ in 0..<max(words, 0) where !target.isEmpty { target.removeLast(Self.wordLength(before: target)) }
        deleteSlide = (slide.origin, target)
        let kept = zip(slide.shown, target).prefix { $0 == $1 }.count
        let removed = slide.shown.count - kept
        let restored = String(target.dropFirst(kept))
        guard removed > 0 || !restored.isEmpty else { return true }
        forgetDeletedWord()
        if removed > 0 { tally.deletes += 1 }
        history.close()
        write(restored, replacing: removed, in: document)
        history.close()
        refreshShift()
        suggestionsChanged()
        return true
    }

    private mutating func forgetDeletedWord() {
        lastSpace = nil
        revert = nil
        if typing.letters.isEmpty { pending = nil }
        typing = WordTaps()
    }

    /// Text that arrives whole, an emoji or what dictation heard: it ends the word in progress, then goes in as it is.
    mutating func insertWhole(_ string: String, in document: some TextDocument) {
        attach(document)
        // Ours: the sign that a shortcut ends with. What is before it is not a word to correct.
        if makeSure(of: document), completesShortcut(string) {
            (lastSpace, revert, stray, typing) = (nil, nil, nil, WordTaps())
            history.close()
            write(string, in: document)
            history.close()
            refreshShift()
            return suggestionsChanged()
        }
        insertWhole(in: document) { _ in string }
    }

    /// Text that arrives whole, made from the text as it is once the word in progress has ended.
    mutating func insertWhole(in document: some TextDocument, _ string: (TextState) -> String) {
        attach(document)
        makeSure(of: document)
        lastSpace = nil
        revert = nil
        replaceWaitingShortcut(in: document)
        commitWord(in: document)
        history.close()
        write(string(text), in: document)
        history.close()
        refreshShift()
        suggestionsChanged()
    }

    /// Ours: what is pasted neither ends the word before it, which could correct it, nor is corrected itself.
    mutating func paste(_ string: String, in document: some TextDocument) {
        attach(document)
        makeSure(of: document)
        (lastSpace, pending, stray, revert) = (nil, nil, nil, nil)
        typing = WordTaps()
        history.close()
        write(string, in: document)
        text.given.add(string.count, text: string)
        history.close()
        refreshShift()
        suggestionsChanged()
    }

    /// Moves the caret, as the space bar trackpad does.
    mutating func moveCursor(by offset: Int, in document: some TextDocument) {
        guard panel == nil else { return }
        attach(document)
        crossing = nil
        lineGoal = nil
        moveCaret(by: offset, in: document)
        forgetWord()
        refreshShift()
        suggestionsChanged()
    }

    /// The character the caret would cross moving one step, -1 left or 1 right, when the engine knows the text there.
    public func character(crossedBy step: Int) -> Character? {
        guard panel == nil, text.isKnown else { return nil }
        return step < 0 ? text.before.last : text.after?.first
    }

    mutating func moveCaret(by offset: Int, in document: some TextDocument) {
        history.clear()
        document.moveCursor(by: offset)
        log?.note(.move(offset))
        text.time = clock?() ?? 0
        replacement = nil
        text.moveCursor(by: offset)
        draft?.moveCursor(by: offset)
    }

    /// Moves the caret down `count` lines, up when negative, as the space bar trackpad does (`Lines`).
    mutating func moveCursor(lines count: Int, in document: some TextDocument) {
        guard panel == nil, let lineLayout else { return }
        attach(document)
        guard text.isKnown else { return }
        let move = Lines.move(count, before: text.before, after: text.after ?? "", goal: lineGoal, layout: lineLayout)
        if move.offset != 0 { moveCursor(by: move.offset, in: document) }
        lineGoal = move.goal
    }

    /// Moves the caret down `count` sentences, up when negative, as the space bar trackpad does (`Sentences`).
    mutating func moveCursor(sentences count: Int, in document: some TextDocument) {
        guard panel == nil else { return }
        attach(document)
        guard text.isKnown else { return }
        let move = Sentences.move(count, before: text.before, after: text.after ?? "")
        if move.offset != 0 { moveCursor(by: move.offset, in: document) }
        crossing = move.crossed ? count.signum() : nil
    }

    mutating func pressShift(doubleTap: Bool) {
        shift = doubleTap && settings.capsLock ? .locked : shift == .off ? .on : .off
        shiftHold = .pressed
        suggestionsChanged()
    }

    mutating func releaseShift(in document: some TextDocument) {
        let typed = shiftHold == .typedWhileHeld
        shiftHold = nil
        guard typed, shift == .on else { return }
        attach(document)
        refreshShift()
    }

    /// The keys while a panel is open: they edit its search, and return closes it. Delete with the search empty deletes
    /// in the app, so a wrong pick can be undone without leaving the panel.
    private mutating func search(_ action: KeyAction, in document: some TextDocument) {
        switch action {
        case .snippetPrefix(let key):
            query += key
        case .character(let key):
            query += shift.isUppercase && layer == .letters ? key.uppercased() : key
            if Self.returnsToLetters.contains(key) { layer = .letters }
        case .space:
            query += " "
            layer = .letters
        case .delete:
            query = String(query.dropLast())
        case .return where fill != nil:
            return nextField(in: document)
        case .return:
            return show(nil, in: document)
        default:
            return
        }
        if let at = fill?.at { fill?.values[at] = query }
        fill?.problem = nil
        if shiftHold != nil { shiftHold = .typedWhileHeld }
        refreshShift()
        suggestionsChanged()
    }

    /// Opens a panel, or closes it with nil, which brings back the keys the field opens with. An open fill closes first,
    /// as back does to it alone, leaving the panel it came from.
    mutating func show(_ panel: Panel?, in document: some TextDocument) {
        if fill != nil {
            cancelFill(in: document)
            if panel == nil { return }
        }
        if panel != nil {
            layer = .letters
        } else if self.panel != nil {
            layer = Self.initialLayer(for: traits.kind)
        }
        opened = panel
        query = ""
        refreshShift()
        suggestionsChanged()
    }

    /// Learns from the last words you kept, the one in progress too. Call when the keyboard goes away.
    public mutating func endSession() {
        guard !sessionEnded else { return }
        let logged = begins(.endSession)
        defer { if logged { ends() } }
        keepWord(in: text)
        corrector?.forgetContext()
        typing = WordTaps()
        sessionEnded = true
    }

    /// Finish learning in the old app before adopting another host’s field and language. An app named where none was is
    /// the host the keyboard was already typing in, named late (FullKeyboard's `KeyboardHost`), so its typing goes on.
    public mutating func changeApp(_ app: String?) {
        let logged = begins(.app(app))
        defer { if logged { ends() } }
        if self.app != nil, self.app != app {
            endSession()
            leaveField()
        }
        self.app = app
        guard corrector?.app != app else { return }
        corrector?.app = app
        suggestionsChanged()
    }

    /// The host's `textDidChange` or `selectionDidChange`. A report showing the keyboard's own edits, even late, changes
    /// nothing; anything else replaces what the engine knows and forgets the word in progress. An emptied field was
    /// sent, so its last words were kept, the one in progress too.
    /// - Parameter isSure: the report is not only late.
    @discardableResult
    public mutating func documentChanged(_ document: some TextDocument, isSure: Bool = false) -> TextState.Report {
        let logged = begins(.host)
        defer { if logged { ends() } }
        let known = text
        if isSure { text.forgetEdits() }
        let report = reconcile(document)
        if report == .changed {
            if replacement?.isRefused(document.textBeforeInput) != true { replacement = nil }
            leaveVisited(known)
            deleteHeld = false
            deleteSlide = nil
            if text.isEmpty, !sessionEnded {
                keepWord(in: known)
                corrector?.forgetContext()
            }
            history.clear()
            sessionEnded = false
            forgetWord()
        }
        if report == .changed || text.before != known.before || text.after != known.after
            || text.selected != known.selected
        {
            refreshShift()
            suggestionsChanged()
        }
        if let goal = lineGoal, goal.landing == nil, text.isKnown { moveCursor(lines: 0, in: document) }
        if let step = crossing, text.isKnown {
            crossing = nil
            let offset = Sentences.settle(step, before: text.before, after: text.after ?? "")
            if offset != 0 { moveCursor(by: offset, in: document) }
        }
        return report
    }

    mutating func refreshShift() {
        guard shift != .locked, shiftHold == nil else { return }
        guard panel == nil else {
            shift = .off
            return
        }
        let mode = settings.autoCapitalization ? traits.autocapitalization : .none
        let capitalize = layer == .letters && Self.shouldCapitalize(text.before, mode: mode)
        shift = capitalize ? .on : .off
    }

    /// The one way text changes: deletes `count` characters before the caret, then inserts `string`, in the host and
    /// in `text` alike.
    mutating func write(_ string: String, replacing count: Int = 0, in document: some TextDocument) {
        if pasteOffer != nil { copied = nil }
        if !text.selected.isEmpty {
            history.clear()
        } else if !replaying {
            history.record(replacing: count, of: text, with: string, in: learner)
        }
        if text.selected.isEmpty { forgetChanges(inLast: count, for: string) } else { changes = [] }
        sessionEnded = false
        crossing = nil
        lineGoal = nil
        beforeReturn = nil
        text.time = clock?() ?? 0
        if clock != nil, count > 0, !string.isEmpty, text.selected.isEmpty {
            replacement = Replacement(
                head: String(text.before.dropLast(count)), original: String(text.before.suffix(count)), written: string, time: text.time)
        } else if count > 0 {
            replacement = nil
        } else {
            replacement?.since += string
        }
        if count > 0 {
            document.deleteBackward(count)
            log?.note(.delete(count))
            text.deleteBackward(count)
            draft?.deleteBackward(count)
        }
        if !string.isEmpty {
            document.insert(string)
            log?.note(.insert(string))
            text.insert(string)
            draft?.insert(string)
        }
    }

    /// Ours: an app can refuse letters, as a full field does, or take them away, as a chat does once a message is sent. iOS shows
    /// us our own letters at once and the truth a moment later. A correction made then would delete what was there before them. So
    /// before anything is replaced, the app has to show what we think it does.
    /// - Returns: whether it does. If not, the word stays as it was typed.
    @discardableResult
    mutating func makeSure(of document: some TextDocument) -> Bool {
        guard let clock else { return true }
        checkReplacement(in: document)
        guard
            let missing = text.missing(
                before: document.textBeforeInput, after: document.textAfterInput, selected: document.selectedText, now: clock())
        else { return true }
        if missing > Self.patience { documentChanged(document, isSure: true) }
        text.disown()
        history.clear()
        forgetWord()
        return false
    }

    /// Something typed that was replaced, until the app was seen to take what took its place.
    struct Replacement {
        var head: String
        var original: String
        var written: String
        /// What was typed after it.
        var since = ""
        var time: Double
        /// A shortcut's text can be longer than all a field takes. Then nothing is left in it.
        var isShortcut = false

        /// The app shows the text without it, though we deleted what was there.
        func isRefused(_ shown: String?) -> Bool {
            let shown = shown ?? ""
            if shown.isEmpty { return isShortcut && head.isEmpty && since.count <= 1 && since != "\n" }
            // A short field shows only the space that came after it, and that could be the end of the long text too.
            if isShortcut, shown == head + since, shown.count < written.count { return true }
            guard !(head + written + since).hasSuffix(shown) else { return false }
            return (head + since).hasSuffix(shown) || head.hasSuffix(shown)
        }
    }

    /// Ours: whether `checkReplacement` has something to look at, a moment from now.
    public var awaitsApp: Bool { replacement != nil }

    /// Ours: a field that is nearly full may take the deleting and refuse the longer word. Then what was typed is put back. Nothing
    /// is, once the field is empty: a message was sent.
    public mutating func checkReplacement(in document: some TextDocument) {
        guard let done = replacement, let clock, clock() - done.time >= 0.25 else { return }
        replacement = nil
        let shown = document.textBeforeInput ?? ""
        guard done.isRefused(shown), text.selected.isEmpty, !done.since.contains("\n") else { return }
        if shown.isEmpty, !text.isShown || !(document.textAfterInput ?? "").isEmpty { return }
        if !shown.isEmpty, (done.head + done.since).hasSuffix(shown), !done.since.isEmpty { document.deleteBackward(done.since.count) }
        // One after the other: a full field takes the word and refuses the space, as it did before.
        for part in [done.original, done.since] where !part.isEmpty { document.insert(part) }
        let given = text.given
        text = TextState()
        text.given = given
        attach(document)
        if done.isShortcut { text.given.add(done.original.count, endingBack: done.since.count) }
        history.clear()
        forgetWord()
        suggestionsChanged()
    }

    /// Reads the host once, the first time the engine meets it.
    mutating func attach(_ document: some TextDocument) {
        guard !text.isKnown else { return }
        reconcile(document)
    }

    /// Takes the host's report into `text`, and into the draft when the keyboard's edits don't explain it or the draft
    /// lost the caret. A field emptied with nothing selected, by a host that had shown its text, was sent; one emptied
    /// from a selection was cut; and an empty report from a host that never shows text says nothing.
    @discardableResult
    private mutating func reconcile(_ document: some TextDocument) -> TextState.Report {
        let known = text
        let window = SessionLog.Window(document)
        log?.note(read: window)
        let report = text.reconcile(before: window.before, after: window.after, selected: window.selected)
        guard draft != nil else { return report }
        if [window.before, window.selected, window.after].contains(where: { !($0 ?? "").isEmpty }) {
            draft?.see(before: window.before?.count ?? 0, after: window.after?.count ?? 0)
        }
        guard report != .behind else { return report }
        if report == .changed, text.isEmpty {
            guard draft?.shown == true else { return report }
            guard !known.selected.isEmpty else {
                finishDraft(sent: true)
                return report
            }
            draft?.place(before: "", selected: "", after: "")
        } else if report == .changed || draft?.isLost == true {
            draft?.place(before: text.before, selected: text.selected, after: text.after ?? "")
            beforeReturn = nil
        }
        return report
    }

    /// The keyboard is in another field now: what the dictations typed into the last one became is what they are.
    public mutating func leaveField() {
        let logged = begins(.leaveField)
        defer { if logged { ends() } }
        finishDraft(sent: false)
        corrector?.forgetContext()
        text = TextState()
        replacement = nil
        sessionEnded = false
        history.clear()
        retyping = Retyping()
        forgetWord()
        if fill != nil { closeFill() }
        finished = nil
        deleteHeld = false
        deleteHeldInSearch = false
        lineGoal = nil
        crossing = nil
        deleteSlide = nil
        swiped = nil
        takenBack = nil
        rewritten = nil
        suggestions = []
        emojiSuggestions = []
        suggestionsBefore = ""
        suggestionsChanged()
    }

    /// The dictations still being followed, which the engine lets go of, for the next keyboard in the same field
    /// (`resume`), since iOS makes a new one each time the keyboard comes up.
    public mutating func takeDraft() -> DictationDraft? {
        defer { (draft, beforeReturn) = (nil, nil) }
        return draft
    }

    /// Goes on following the dictations another keyboard was following in this field, from the next window the host shows.
    public mutating func resume(_ draft: DictationDraft) {
        guard !traits.isPrivate else { return }
        finishDraft(sent: false)
        self.draft = draft
        self.draft?.lose()
    }

    private mutating func finishDraft(sent: Bool) {
        guard let draft else { return }
        dictations += ((sent ? beforeReturn : nil) ?? draft).outcomes(sent: sent)
        self.draft = nil
        beforeReturn = nil
    }

    /// What dictations became since the last take, once each one's field was sent or left.
    public mutating func takeDictations() -> [DictationDraft.Outcome] {
        defer { dictations = [] }
        return dictations
    }

    mutating func forgetWord() {
        lastSpace = nil
        pending = nil
        typing = WordTaps()
        stray = nil
        revert = nil
        changes = []
        movedSpace = false
    }
}

extension TypingEngine {
    static let returnsToLetters: Set<String> = ["'"]
    static let wordEnders: Set<String> = [".", ",", "!", "?", ";", ":"]
    static let sentenceEnders: Set<Character> = [".", "!", "?"]
    static let closers: Set<Character> = [")", "]", "\"", "'", "”", "’"]

    static func initialLayer(for kind: InputKind) -> KeyboardLayer {
        switch kind {
        case .number, .decimal: .numbers
        default: .letters
        }
    }

    static func shouldCapitalize(_ text: String?, mode: Autocapitalization) -> Bool {
        let text = text ?? ""
        switch mode {
        case .none:
            return false
        case .allCharacters:
            return true
        case .words:
            return text.last.map { $0.isWhitespace } ?? true
        case .sentences:
            guard let last = text.last(where: { $0 != " " && $0 != "\t" }) else { return true }
            return last.isNewline || (text.last == " " && sentenceEnders.contains(last))
        }
    }

    /// The quote `language` types for " or ': one that opens at the start of the text, after a space or an opener, and
    /// otherwise one that closes.
    static func smartQuote(_ text: String, after before: String?, in language: Language) -> String {
        let opens = Words.startsWord(after: before?.last)
        switch text {
        case "'": return language.quotes[opens ? 2 : 3]
        case "\"": return language.quotes[opens ? 0 : 1]
        default: return text
        }
    }

    /// What dictation heard, fitted between the text around the caret. The speech model writes every dictation as
    /// sentences of their own, so one that goes into the middle of a sentence starts lowercase (unless the lexicon
    /// spells its first word capitalized, as a name or "I"), and loses its final period when the sentence goes on after
    /// it. Its capitals follow the field's and Auto-Capitalization's, as typing's do: with none, a sentence's first word
    /// is lowered where the lexicon spells it lowercase, and so is "I", leaving names; with sentences, each sentence starts
    /// with a capital. It's spaced from the words on either side.
    static func fitted(
        _ heard: String, between before: String, and after: String?, lexicon: Lexicon?, capitals: Autocapitalization
    ) -> String {
        var heard = Array(heard)
        let last = before.last { $0 != " " && $0 != "\t" && !closers.contains($0) }
        let startsSentence = last.map { $0.isNewline || sentenceEnders.contains($0) } ?? true
        for (index, start) in sentenceStarts(in: heard).enumerated() {
            let word = String(heard[start...].prefix(while: Words.isWordCharacter))
            let opensSentence = index > 0 || startsSentence
            let next = start + word.count
            if next + 1 < heard.count, heard[next] == "@" || heard[next] == "." && heard[next + 1].isLetter { continue }
            if !opensSentence || capitals == .none {
                if word.dropFirst() == word.lowercased().dropFirst(), lexicon?.canonical(word) == word.lowercased() {
                    heard[start] = Character(heard[start].lowercased())
                }
            } else if capitals == .sentences, word == word.lowercased() {
                heard[start] = Character(heard[start].uppercased())
            }
        }
        if capitals == .none {
            for word in Words.ranges(in: heard) where spellsI(heard[word]) { heard[word.lowerBound] = "i" }
        }
        var fitted = String(heard)
        if let next = after?.first, !next.isWhitespace {
            if next.isLowercase || wordEnders.contains(String(next)), fitted.hasSuffix("."), !fitted.hasSuffix("..") {
                fitted.removeLast()
            }
            if !wordEnders.contains(String(next)), !closers.contains(next) { fitted += " " }
        }
        let joins = !Words.startsWord(after: before.last)
        return (joins ? " " : "") + fitted
    }

    /// Where each sentence's first word starts in dictated text: at its start, and after a period, question mark,
    /// exclamation mark or line break, past any spaces and openers, but not after "A.M." or "e.g." the model went on
    /// from in lowercase.
    private static func sentenceStarts(in text: [Character]) -> [Int] {
        var starts: [Int] = []
        var expecting = true
        for (at, character) in text.enumerated() {
            if expecting, Words.isWordCharacter(character) {
                if character.isLetter { starts.append(at) }
                expecting = false
            } else if character.isNewline
                || sentenceEnders.contains(character) && (at + 1 == text.count || text[at + 1].isWhitespace)
            {
                expecting =
                    !Words.closesAbbreviation(text, at: at)
                    || text[(at + 1)...].first { !$0.isWhitespace }?.isLowercase != true
            } else if expecting, !character.isWhitespace, !Words.openers.contains(character), character != "•" {
                expecting = false
            }
        }
        return starts
    }

    private static func spellsI(_ word: ArraySlice<Character>) -> Bool {
        guard word.first == "I" else { return false }
        let rest = word.dropFirst()
        return rest.isEmpty
            || ["'", "’"].contains(rest.first) && ["m", "ll", "ve", "d"].contains(String(rest.dropFirst()))
    }

    static func endsSentenceable(_ text: String?) -> Bool {
        guard let text, text.last == " " else { return false }
        let beforeSpace = text.dropLast()
        guard let previous = beforeSpace.last else { return false }
        return previous.isLetter || previous.isNumber || closers.contains(previous)
    }

    static func wordLength(before text: String?) -> Int {
        guard let text, !text.isEmpty else { return 1 }
        let reversed = text.reversed()
        let whitespace = reversed.prefix { $0.isWhitespace }.count
        let rest = reversed.dropFirst(whitespace)
        guard let first = rest.first else { return max(whitespace, 1) }
        let isWord = first.isLetter || first.isNumber
        let word = isWord ? rest.prefix { $0.isLetter || $0.isNumber || $0 == "'" || $0 == "’" }.count : 1
        return whitespace + word
    }
}
