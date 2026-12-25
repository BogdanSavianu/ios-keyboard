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

    private let document: any TextDocument

    public init(document: any TextDocument, settings: Settings = Settings()) {
        self.document = document
        self.settings = settings
        engine = TypingEngine()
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
        own.autoCorrection = false
        own.predictiveText = false
        own.slideToType = false
        own.snippetPrefix = ""
        if engine.settings != own { engine.settings = own }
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
            layer: engine.layer, kind: engine.traits.kind, pad: place.pad,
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
            if key.action == .emoji { return showsEmoji = true }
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
        let layer = engine.layer
        let handled = engine.handle(event, in: document)
        if engine.layer != layer {
            layOut()
        } else if handled {
            changed()
        }
    }

    /// The field the keyboard is in, and its text. Called whenever the app reports a change, ours or its own.
    public func sync(_ traits: InputTraits) {
        let (layer, kind) = (engine.layer, engine.traits.kind)
        engine.update(traits)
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
        return KeyFace(
            key, trailing: false,
            context: KeyFaceContext(
                device: .phone, layer: layer ?? engine.layer, kind: .text, shift: engine.shift, returnKind: traits.returnKind,
                returnEnabled: !traits.returnRequiresText || hasText))
    }

    /// The keyboard is going away.
    public func leave() {
        fingers.cancelAll()
        showsEmoji = false
        engine.endSession()
    }
}
