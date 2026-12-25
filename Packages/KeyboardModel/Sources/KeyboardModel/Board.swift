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
    public private(set) var engine: TypingEngine
    public private(set) var grid = KeyGrid()
    public private(set) var metrics = Metrics(.folded, split: false)
    public private(set) var posture = Posture.folded
    public private(set) var place: Place?
    public private(set) var shown: Shown?
    public let fingers = Fingers()
    public var settings: Settings { didSet { if settings != oldValue { apply() } } }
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
        engine.correctsOnlyWhenAsked = true
        engine.clock = clock
        engine.corrector = corrector
        apply()
        fingers.resolve = { [unowned self] x, y in key(atX: x, y: y) }
        fingers.offer = { [unowned self] key in
            let isCapital = engine.layer == .letters && (engine.shift.isUppercase || fingers.holdsShift)
            return key.alternates.map { isCapital ? Accents.capital($0) : $0 }
        }
        fingers.send = { [unowned self] in send($0) }
        fingers.deleteWord = { [unowned self] in
            engine.deleteWord(in: self.document)
            layOut()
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
        if engine.keepsOutcomes != settings.keepsLog { engine.keepsOutcomes = settings.keepsLog }
        layOut()
    }

    /// The key a touch means. What was learned moves the borders between keys, never past a key's middle: a tap there is
    /// always that key.
    public func key(atX x: Double, y: Double) -> (row: Int, key: Int)? {
        guard let nearest = grid.index(atX: x, y: y) else { return nil }
        let frame = grid.rows[nearest.row][nearest.key].frame
        if abs(x - frame.midX) < frame.width * 0.25, abs(y - frame.midY) < frame.height * 0.25 { return nearest }
        guard let learned = engine.key(atX: x, y: y, in: grid) else { return nearest }
        // The globe is iOS's own button, and its borders stay where that is.
        return grid.rows[learned.row][learned.key].key.action == .nextKeyboard ? nearest : learned
    }

    public func layOut(_ place: Place) {
        guard place.width > 0, place != self.place else { return }
        if place.width != self.place?.width { fingers.typeHeld() }
        self.place = place
        layOut()
    }

    private func layOut() {
        guard let place else { return }
        posture = Posture(width: place.width, isShort: place.isShort)
        let split = settings.isSplit(posture) && place.pad == nil
        metrics = Metrics(posture, split: split, spacing: settings.spacing, width: place.width)
        let request = KeyLayoutRequest(
            layer: engine.layer, kind: searchesEmoji ? .text : engine.traits.kind, pad: place.pad,
            showsGlobe: place.showsGlobe, isSplit: split)
        let shown = Shown(request: request, metrics: metrics, width: place.width)
        guard shown != self.shown else { return changed() }
        self.shown = shown
        // Taps are learned apart for each way of holding the phone.
        let signature = "\(posture.rawValue)\(split ? "-split" : "")-\(engine.layer)"
        grid = KeyGrid(KeyLayouts.layout(request), width: place.width, metrics: metrics.grid(), signature: signature)
        fingers.use(grid)
        engine.use(grid)
        changed()
    }

    /// The last press on shift turned caps lock off.
    private var endsCapsLock = false

    private func send(_ event: KeyboardEvent) {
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

    /// The field the keyboard is in, and its text. Called whenever the app reports a change, ours or its own.
    public func sync(_ traits: InputTraits) {
        let (layer, kind) = (engine.layer, engine.traits.kind)
        if traits.isPrivate, beforePrivate == nil { beforePrivate = engine.tally }
        // The keys must never write a search while another field waits for them.
        if engine.traits != traits { endSearch() }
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
        guard shown.request.pad == nil else { return [] }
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
        let text = settings.spaceText.trimmingCharacters(in: .whitespaces)
        if key.action == .space, !text.isEmpty { face.corner = text }
        return face
    }

    /// The keyboard is going away.
    public func leave() {
        fingers.cancelAll()
        endSearch()
        showsEmoji = false
        engine.endSession()
    }
}
