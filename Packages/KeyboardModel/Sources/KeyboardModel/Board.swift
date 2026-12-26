import Foundation
import KeyboardCore

/// The room and the field the keyboard is in, as the view reports them on every layout.
public struct Place: Hashable, Sendable {
    public var width: Double
    public var isShort: Bool
    public var showsGlobe: Bool
    public var pad: Pad?

    public init(width: Double, isShort: Bool, showsGlobe: Bool = true, pad: Pad? = nil) {
        self.width = width
        self.isShort = isShort
        self.showsGlobe = showsGlobe
        self.pad = pad
    }
}

/// Which keys are shown and how large: two equal ones have the same grid.
public struct Shown: Hashable, Sendable {
    public var request: KeyLayoutRequest
    public var metrics: Metrics
    public var width: Double
}

/// The keyboard without its screen: the engine, the keys as they are now, and the fingers on them. The view passes touches in
/// and draws what comes out; the tests do the same without a view.
public final class Board {
    public internal(set) var engine: TypingEngine
    public private(set) var grid = KeyGrid()
    public private(set) var metrics = Metrics(.folded, split: false)
    public private(set) var posture = Posture.folded
    public private(set) var place: Place?
    public private(set) var shown: Shown?
    public let fingers = Fingers()
    public var settings: Settings { didSet { if settings != oldValue { apply() } } }
    /// The text replacements in the Settings of iOS. One's own go before them.
    public var systemShortcuts: [Shortcut] = [] { didSet { if systemShortcuts != oldValue { apply() } } }
    private var shortcuts: [Shortcut] = []
    /// The space around the keys, which the look has. When it changes, a letter that is held stays the one that was touched.
    public var spacing = Spacing() {
        didSet {
            guard spacing != oldValue, place != nil else { return }
            fingers.typeHeld()
            layOut()
        }
    }
    /// The keys, what is printed on them, or the suggestions changed.
    public var changed: () -> Void = {}
    /// The emoji are where the keys were.
    public var showsEmoji = false {
        didSet {
            guard showsEmoji != oldValue else { return }
            fingers.cancelAll()
            changed()
        }
    }

    /// What lies where the letters were.
    public private(set) var panel: ToolPanel?
    public private(set) var calculator = Calculator()
    /// What only the phone can do: paste, close, and what the clipboard needs when it opens.
    public var asks: (KeyTool) -> Void = { _ in }
    /// Whether the keys are split now, for each posture somebody changed it in with the key for it.
    public var splits: [Posture: Bool] = [:] { didSet { if splits != oldValue { layOut() } } }

    public func open(_ panel: ToolPanel?) {
        guard panel != self.panel else { return }
        fingers.cancelAll()
        if panel != nil { endSearch() }
        showsEmoji = false
        self.panel = panel
        if panel == .calculator { calculator = Calculator(mark: calculator.mark) }
        if panel == .clipboard { asks(.clipboard) }
        layOut()
    }

    /// The letters, whatever was open.
    public func showLetters() {
        endSearch()
        showsEmoji = false
        open(nil)
        guard engine.layer != .letters else { return }
        fingers.cancelAll()
        engine.perform(.layer(.letters), in: document)
        layOut()
    }

    /// Does what a key of the upper row says, or a letter that was held.
    public func perform(_ tool: KeyTool) {
        switch tool {
        case .calculator: open(panel == .calculator ? nil : .calculator)
        case .clipboard: open(panel == .clipboard ? nil : .clipboard)
        case .emoji:
            open(nil)
            showsEmoji = true
        case .undo, .redo:
            engine.handle(.trigger(Key(tool == .undo ? .undo : .redo)), in: document)
            changed()
        case .left, .right:
            engine.handle(.cursor(offset: tool == .left ? -1 : 1), in: document)
            changed()
        case .split:
            fingers.cancelAll()
            splits[posture] = !isSplit
        case .paste, .close: asks(tool)
        }
    }

    /// Writes a text as it is: from the clipboard, the calculator, or one of somebody's own.
    public func write(_ text: String) {
        guard !text.isEmpty else { return }
        endSearch()
        open(nil)
        engine.handle(.paste(text), in: document)
        changed()
    }

    private var isSplit: Bool { place?.pad == nil && (splits[posture] ?? settings.isSplit(posture)) }

    /// The keys write what to look for among the emoji, and nothing in the app.
    public var searchesEmoji: Bool { engine.panel == .emoji }
    public var emojiQuery: String { engine.query }

    /// From the emoji to the keys, and back.
    public func searchEmoji(_ searches: Bool) {
        guard searches != searchesEmoji else { return }
        fingers.cancelAll()
        engine.handle(.panel(searches ? .emoji : nil), in: document)
        showsEmoji = !searches
        layOut()
    }

    /// The keys write in the app again, without the emoji first.
    private func endSearch() {
        guard searchesEmoji else { return }
        engine.handle(.panel(nil), in: document)
        layOut()
    }

    let document: any TextDocument
    private var counted = TypingTally()
    /// How much had been typed when a private field began: what is typed in it is not even counted.
    private var beforePrivate: TypingTally?

    /// The words arrive after the keys: reading them must not keep the keyboard from showing.
    public func use(_ corrector: Corrector) {
        engine.corrector = corrector
        if !grid.rows.isEmpty { engine.use(grid) }
        engine.suggestionsChanged()
        changed()
    }

    /// There is a place for suggestions above the keys.
    public var showsSuggestions: Bool { settings.suggests && engine.showsSuggestions }

    public var suggestions: [Suggestion] { engine.suggestions }

    /// A suggestion was tapped: it takes the place of the word being typed.
    /// - Parameter time: when the finger came down on it.
    public func accept(_ suggestion: Suggestion, at time: Double = .infinity) {
        fingers.typeHeld(before: time)
        if var job = suggestionJob() {
            // The tap came before the ranking for the last letter: what was tapped counts only if it is still offered.
            job.run()
            engine.finish(job)
        }
        if engine.accept(suggestion, in: document) { fingers.dropLetters(before: time) }
        layOut()
    }

    /// Whether words can be taken off the suggestions here. Nothing is kept from a private field, this neither.
    public var keepsRefusals: Bool { !engine.traits.isPrivate && engine.corrector != nil }

    /// Whether it is one word of ours. Not what was typed, nor a shortcut.
    public static func canRefuse(_ suggestion: Suggestion) -> Bool {
        [.candidate, .correction].contains(suggestion.kind) && !suggestion.text.contains(where: \.isWhitespace)
            && suggestion.text.contains(where: \.isLetter)
    }

    /// This word is not offered again, nor put in.
    public func refuse(_ suggestion: Suggestion) {
        guard keepsRefusals, Self.canRefuse(suggestion), let corrector = engine.corrector else { return }
        corrector.changeMemory { $0.refuse(suggestion.text) }
        engine.suggestionsChanged()
        layOut()
    }

    /// The word the undo button brings back, nil when no correction is near.
    public var undoable: String? { engine.undoable }

    /// Takes the last correction back, to the word the button showed. What was typed after it stays.
    public func undoCorrection(to original: String, at time: Double = .infinity) {
        // Before a key that is still held: a space would finish a word, and that may be corrected.
        engine.undoChange(to: original, in: document)
        fingers.typeHeld(before: time)
        layOut()
    }

    /// Whether the app still has to show that it took a correction: look with `checkApp` a moment later.
    public var awaitsApp: Bool { engine.awaitsApp }

    public func checkApp() {
        let before = engine.text.before
        engine.checkReplacement(in: document)
        if engine.text.before != before { changed() }
    }

    /// Suggestions are ranked by a `SuggestionJob`, on another thread, so that no key waits for them.
    public var ranksElsewhere: Bool {
        get { engine.defersSuggestions }
        set { engine.defersSuggestions = newValue }
    }

    public func suggestionJob() -> SuggestionJob? { engine.suggestionJob() }

    public func finish(_ job: SuggestionJob) {
        engine.finish(job)
        changed()
    }

    /// - Parameter corrector: without one, letters come out as they are tapped.
    /// - Parameter clock: seconds, to tell an app that is slow from one that refuses letters.
    public init(
        document: any TextDocument, settings: Settings = Settings(), corrector: Corrector? = nil,
        clock: @escaping @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.document = document
        self.settings = settings
        engine = TypingEngine()
        engine.undoesWithDelete = true
        if let mark = Locale.current.decimalSeparator?.first { use(mark: mark) }
        engine.correctsOnlyWhenAsked = true
        engine.clock = clock
        engine.corrector = corrector
        apply()
        fingers.resolve = { [unowned self] x, y in key(atX: x, y: y) }
        fingers.offer = { [unowned self] in offer($0) }
        fingers.send = { [unowned self] in send($0) }
        fingers.act = { [unowned self] held in
            switch held {
            case .tool(let tool): perform(tool)
            case .phrase(let text): write(text)
            case .letter: break
            }
        }
        fingers.deleteWord = { [unowned self] in
            // Held down in the calculator, delete must never reach the app.
            guard panel == nil else { return calculate(.down(Key(.delete), tapCount: 1)) }
            engine.deleteWord(in: self.document)
            layOut()
        }
    }

    /// What comes before a number's fraction, where somebody lives.
    public func use(mark: Character) {
        engine.ownDecimalMark = mark
        calculator = Calculator(mark: mark)
    }

    private func offer(_ key: Key) -> [Held] {
        guard panel == nil else { return [] }
        let isLetters = engine.layer == .letters && place?.pad == nil
        let isCapital = isLetters && (engine.shift.isUppercase || fingers.holdsShift)
        return key.held(isLetters: isLetters, isCapital: isCapital, hotkey: hotkey(of: key))
    }

    /// What holding this key does now, apart from letters.
    public func hotkey(of key: Key) -> Hotkey? {
        guard panel == nil, engine.layer == .letters, place?.pad == nil, !searchesEmoji, case .character(let value) = key.action
        else { return nil }
        return settings.hotkey(on: value)
    }

    public func run(_ hotkey: Hotkey) { fingers.act(hotkey.held) }

    /// The row of tools is shown, right above the letters.
    public var showsTools: Bool { grid.rows.first?.first.map { KeyTool($0.key) != nil } == true }
    /// The tool whose panel is open.
    public var openTool: KeyTool? {
        switch panel {
        case .calculator: .calculator
        case .clipboard: .clipboard
        case nil: nil
        }
    }

    private func apply() {
        var own = KeyboardSettings()
        own.autoCapitalization = settings.capitalizes
        own.periodShortcut = settings.doubleSpacePeriod
        own.smartPunctuation = settings.smartPunctuation
        own.autoCorrection = settings.corrects
        own.predictiveText = settings.suggests
        own.slideToType = false
        own.snippetPrefix = ""
        if engine.settings != own { engine.settings = own }
        let all = settings.shortcuts + (settings.usesSystemShortcuts ? systemShortcuts : [])
        if all != shortcuts { (shortcuts, _) = (all, engine.use(all)) }
        if engine.keepsOutcomes != settings.keepsLog { engine.keepsOutcomes = settings.keepsLog }
        layOut()
    }

    /// Taps are learned apart for each way of holding the phone, and for each arrangement of rows above the letters.
    /// The halves of a split keyboard too: close together, thumbs aim another way. What is after a "+" only gives a hint to the others.
    static func signature(_ posture: Posture, split: Bool, isCompact: Bool = false, rows: UpperRows = [], _ layer: KeyboardLayer = .letters) -> String {
        "\(posture.rawValue)\(split ? "-split\(isCompact ? "+compact" : "")" : "")\(rows.name)-\(layer)"
    }

    /// The key a touch means. What was learned moves the borders between keys, never past a key's middle: a tap there is
    /// always that key.
    public func key(atX x: Double, y: Double) -> (row: Int, key: Int)? {
        guard panel == nil else { return grid.index(atX: x, y: y) }
        guard showsTools else { return engine.key(atX: x, y: y, in: grid) }
        return engine.key(atX: x, y: Self.meant(y, on: grid, edge: fingers.typedLately ? Self.toolEdge.typing : Self.toolEdge.usual), in: grid)
    }

    /// Thumbs land high on the top letters, and a tool in the middle of a word is nearly always a letter that was missed. It costs more than a tool
    /// tapped twice.
    /// - Parameter edge: how much of a tool's height belongs to the row under it.
    static func meant(_ y: Double, on grid: KeyGrid, edge: Double) -> Double {
        guard grid.rows.count > 1, let tool = grid.rows[0].first?.frame, let below = grid.rows[1].first?.frame else { return y }
        return y > tool.y + tool.height * (1 - edge) ? max(y, below.y) : y
    }

    /// How much of a tool's height, from its lower end, belongs to the letters under it: right after a letter, and otherwise.
    nonisolated(unsafe) static var toolEdge = (typing: 0.25, usual: 0.1)

    public func layOut(_ place: Place) {
        guard place.width > 0, place != self.place else { return }
        if place.width != self.place?.width { fingers.typeHeld() }
        self.place = place
        layOut()
    }

    private func layOut() {
        guard let place else { return }
        posture = Posture(width: place.width, isShort: place.isShort)
        let split = isSplit && panel == nil
        let request = KeyLayoutRequest(
            layer: engine.layer, kind: searchesEmoji ? .text : engine.traits.kind, pad: place.pad,
            showsGlobe: place.showsGlobe, isSplit: split,
            tools: settings.tools(in: posture),
            hasNumberRow: settings.showsNumberRow, hasNumbersOnLetters: settings.showsNumbersOnLetters,
            panel: place.pad == nil ? panel : nil, mark: calculator.mark)
        metrics = Metrics(posture, split: split, compact: settings.compact, spacing: spacing, width: place.width, shortRows: request.shortRows)
        let shown = Shown(request: request, metrics: metrics, width: place.width)
        guard shown != self.shown else { return changed() }
        self.shown = shown
        let signature = Self.signature(posture, split: split, isCompact: settings.isCompact, rows: request.upperRows, engine.layer)
        grid = KeyGrid(
            KeyLayouts.layout(request), width: place.width, metrics: metrics.grid(), signature: request.panel == nil ? signature : "")
        fingers.use(grid)
        // A panel's keys are not letters, and teach nothing.
        if request.panel == nil { engine.use(grid) }
        changed()
    }

    /// The last press on shift turned caps lock off.
    private var endsCapsLock = false

    private func send(_ event: KeyboardEvent) {
        if case .trigger(let key) = event, let tool = KeyTool(key) { return perform(tool) }
        if panel != nil { return calculate(event) }
        if case .trigger(let key) = event {
            if key.action == .emoji {
                if searchesEmoji { searchEmoji(false) } else { showsEmoji = true }
                return
            }
            if key.action == .nextKeyboard { return }
        }
        if case .down(let key, _) = event, key.action == .shift { endsCapsLock = engine.shift == .locked }
        // Pressing shift where a capital was due turns it off. If letters then come while it is held, capitals were meant.
        if case .type(let key, _) = event, key.action != .space, engine.layer == .letters, engine.shift == .off, fingers.holdsShift,
            !endsCapsLock
        {
            engine.handle(.up(Key(.shift)), in: document)
            engine.handle(.down(Key(.shift), tapCount: 1), in: document)
        }
        let (layer, wasSearching) = (engine.layer, searchesEmoji)
        let handled = engine.handle(event, in: document)
        if engine.layer != layer || wasSearching != searchesEmoji {
            layOut()
        } else if handled {
            changed()
        }
    }

    /// What is pressed while a panel is open, which never reaches the app.
    private func calculate(_ event: KeyboardEvent) {
        switch event {
        case .type(let key, _): if case .character(let sign) = key.action { calculator.press(sign) }
        case .down(let key, _) where key.action == .delete: calculator.delete()
        case .down(let key, _) where key.action == .layer(.letters): return open(nil)
        default: return
        }
        changed()
    }

    /// The field the keyboard is in, and its text. Called whenever the app reports a change, ours or its own.
    public func sync(_ traits: InputTraits) {
        let (layer, kind) = (engine.layer, engine.traits.kind)
        if traits.isPrivate, beforePrivate == nil { beforePrivate = engine.tally }
        // The keys must never write a search while another field waits for them.
        if engine.traits != traits {
            endSearch()
            if panel != nil { open(nil) }
        }
        engine.update(traits)
        if !traits.isPrivate, let before = beforePrivate {
            counted = counted + (engine.tally - before)
            beforePrivate = nil
        }
        engine.documentChanged(document)
        if engine.layer != layer || engine.traits.kind != kind { layOut() } else { changed() }
    }

    public func type(emoji: String, base: String?) {
        engine.handle(.emoji(emoji, base: base), in: document)
        changed()
    }

    public func deleteBackward() {
        engine.handle(.down(Key(.delete), tapCount: 1), in: document)
        engine.handle(.up(Key(.delete)), in: document)
        changed()
    }

    /// For the correction log: what was changed since last time, and how much was typed.
    public func takeLog() -> (outcomes: [Outcome], tally: TypingTally, keys: String) {
        let now = beforePrivate ?? engine.tally
        defer { counted = now }
        return (engine.takeOutcomes(), now - counted, grid.signature)
    }

    public var emojiHistory: EmojiHistory {
        get { engine.emojiHistory }
        set { engine.emojiHistory = newValue }
    }

    /// The keys as they would be on another layer.
    public func keys(on layer: KeyboardLayer) -> [(key: Key, frame: Rect)] {
        guard var shown else { return [] }
        if shown.request.layer == layer { return Array(grid.rows.joined()) }
        guard shown.request.pad == nil, shown.request.panel == nil else { return [] }
        shown.request.layer = layer
        return Array(KeyGrid(KeyLayouts.layout(shown.request), width: shown.width, metrics: metrics.grid(), signature: "").rows.joined())
    }

    /// What is on each key now: letters large or small, the return key's name.
    public func face(of key: Key, on layer: KeyboardLayer? = nil) -> KeyFace {
        let traits = engine.traits
        let hasText = !engine.text.before.isEmpty || !(engine.text.after ?? "").isEmpty
        var face = KeyFace(
            key, trailing: false,
            context: KeyFaceContext(
                device: .phone, layer: layer ?? engine.layer, kind: .text, shift: engine.shift,
                // It only closes the search.
                returnKind: searchesEmoji ? .default : traits.returnKind,
                returnEnabled: searchesEmoji || !traits.returnRequiresText || hasText))
        if let tool = KeyTool(key) {
            face.content = .symbol(tool.symbol)
            face.isDimmed = tool == .undo && !engine.canUndo || tool == .redo && !engine.canRedo
        }
        if key.action == .character("( )") { face.content = .text("( )") }
        let text = settings.spaceText.trimmingCharacters(in: .whitespaces)
        if key.action == .space, !text.isEmpty { face.corner = text }
        return face
    }

    /// The keyboard is going away.
    public func leave() {
        fingers.cancelAll()
        endSearch()
        showsEmoji = false
        open(nil)
        engine.endSession()
    }
}
