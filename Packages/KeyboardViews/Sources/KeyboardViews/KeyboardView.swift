import KeyboardCore
import KeyboardModel
import UIKit

/// The whole keyboard in one view, which takes every touch itself: a view per key would lose the ones that land between
/// them.
public final class KeyboardView: UIView {
    public let board: Board
    public var showsGlobe = false { didSet { if showsGlobe != oldValue { setNeedsLayout() } } }
    public var pad: Pad? { didSet { if pad != oldValue { setNeedsLayout() } } }
    /// Words to show above the keys where nothing is typed, as in the app.
    public var samples: [Suggestion]? { didSet { if samples != oldValue { setNeedsLayout() } } }
    /// The strip above the keys, for suggestions. It is there from the start where there will be some, so the keys stay put.
    public var allowsBar = true { didSet { if allowsBar != oldValue { setNeedsLayout() } } }
    /// iOS puts its own gray behind a keyboard. In the app there is none, so we draw it.
    public var drawsBoard = false { didSet { if drawsBoard != oldValue { setNeedsLayout() } } }
    /// The app asks for a dark or light keyboard, whatever the phone is set to.
    public var hostIsDark = false { didSet { if hostIsDark != oldValue { render() } } }
    public var clicks: () -> Void = {}
    /// A word was removed from the suggestions, which has to be kept.
    public var refused: () -> Void = {}
    public var haptics: KeyHaptics? { didSet { if haptics !== oldValue { oldValue?.stop(for: self) } } }
    public var isActive = true
    /// A key was touched; how long until everything was handed to the system.
    public var measured: ((Double) -> Void)?
    public var openedEmoji: ((Double) -> Void)?

    /// In the app a tap can choose a key instead of typing with it. Nothing is typed as long as this is there.
    public var picking: Picking? {
        didSet {
            guard picking != oldValue else { return }
            // The keys to choose from are the letters, whatever was tried before.
            if oldValue == nil { board.showLetters() }
            elements = nil
            withoutActions { for key in keys { key.layer.opacity = 1 } }
            setNeedsLayout()
        }
    }
    /// - Parameter place: its middle among the letters, 0 to 1 from the upper left, by which a look colors it.
    public var picked: ((_ name: String, _ place: CGPoint) -> Void)?
    private let rings = CALayer()
    /// One for each key, on it. Only the app has them.
    private var notes: [(layer: CALayer, note: KeyNote?)] = []
    private var pickedAt: Int?

    /// Which keys can be chosen, by the names they have in a look (`Theme.name(of:on:)`). The others are faint.
    public struct Picking: Equatable {
        private var only: Set<String>?
        private var refused: Set<String> = []
        /// These have a ring around them, and what VoiceOver says about each.
        public var marked: [String: String] = [:]
        /// This one is being changed.
        public var chosen: String?
        /// Whether the chosen one is tinted too, which would change its color.
        public var tints = true
        /// What each key does, small on it.
        public var uses: [String: KeyUses] = [:]

        public init(offered: Set<String>, marked: [String: String] = [:], chosen: String? = nil) {
            (only, self.marked, self.chosen) = (offered, marked, chosen)
        }

        /// Every key but these.
        public init(allBut refused: Set<String> = [], chosen: String?, uses: [String: KeyUses] = [:]) {
            (self.refused, self.chosen, tints, self.uses) = (refused, chosen, false, uses)
        }

        public func offers(_ name: String) -> Bool { only?.contains(name) ?? !refused.contains(name) }
    }

    private let housing = CALayer()
    private let screws = [CALayer(), CALayer()]
    private let shadow = CALayer()
    private let keysLayer = CALayer()
    private let light = LightPlayer()
    private let choices = ChoicesView()
    let bar = SuggestionBar()
    private var knob: KnobView?
    /// Only while the knob is held.
    private(set) var knobStage: KnobStage?
    /// In the keyboard the knob is the phone's volume. In the app it only turns.
    public var movesVolume = false
    private var volume: SystemVolume?
    private var holes: [CALayer] = []
    private var pierced: (holes: Holes, color: Tint, scale: Double)?
    private var keys: [(layer: CALayer, figure: CALayer, print: CALayer, small: CALayer, cap: Cap?)] = []
    private let flash = CALayer()
    private var caps = Caps()
    private var theme = Theme(.night)
    /// The letters and the numbers lie differently: both shadows are kept.
    private var shadows: [(frames: [CGRect], plate: Case.Plate, theme: Theme, picture: CGImage?)] = []
    private var cased: Cased?
    private struct Cased: Equatable {
        var housing: Housing
        var plate: Case.Plate?
        var size: CGSize
    }
    private var height: NSLayoutConstraint!
    private var touches: [UITouch: (id: Int, key: Int?)] = [:]
    private var lastTouch = 0
    private var timer: Timer?
    private var globeButton: UIControl?
    /// Whether Apple's emoji keyboard is among the user's. Only it can put a sticker in: the panel has a button that leads to it.
    public var offersStickers = false
    private weak var globeTarget: AnyObject?
    private var listKeyboards: Selector?
    private var leftGlobe = false
    private var elements: (shown: Shown, top: Double, keys: [KeyElement])?
    private var emoji: EmojiPanel?
    private var searchBar: EmojiSearchBar?
    private var panelBar: PanelBar?
    private var clipboard: ClipboardPanel?
    /// What was copied, for the clipboard's panel.
    public var clips = Clips.isOff { didSet { if clips != oldValue, board.panel == .clipboard { render() } } }
    public var pinClip: (ClipboardHistory.Item) -> Void = { _ in }
    public var deleteClip: (ClipboardHistory.Item) -> Void = { _ in }
    private var kept: (shown: Shown, theme: Theme)?

    public init(document: any TextDocument, settings: Settings) {
        board = Board(document: document, settings: settings)
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        height = heightAnchor.constraint(equalToConstant: 270)
        height.priority = .required - 1
        height.isActive = true
        flash.opacity = 0
        keysLayer.addSublayer(flash)
        flash.zPosition = 2
        for sublayer in [housing, shadow, keysLayer, light.layer, rings, choices.layer] { layer.addSublayer(sublayer) }
        for screw in screws { housing.addSublayer(screw) }
        addSubview(bar)
        // The letters a held key offers may reach over the bar.
        choices.layer.zPosition = 2
        bar.pressed = { [weak self] in
            self?.clicks()
            self?.haptics?.press(.character(""))
        }
        bar.pick = { [weak self] in self?.pick($0, at: $1) }
        bar.asks = { [weak self] in self?.haptics?.press(.delete) }
        board.ranksElsewhere = true
        board.changed = { [weak self] in self?.render() }
        board.fingers.feedback = { [weak self] in self?.show($0) }
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (view: Self, _) in view.render() }
        registerForTraitChanges([UITraitVerticalSizeClass.self]) { (view: Self, _) in view.setNeedsLayout() }
        for name in [UIAccessibility.reduceMotionStatusDidChangeNotification, .NSProcessInfoPowerStateDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(playedLightChanged), name: name, object: nil)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc nonisolated private func playedLightChanged() {
        Task { @MainActor [weak self] in self?.render() }
    }

    // MARK: Layout

    override public func layoutSubviews() {
        super.layoutSubviews()
        keepTop()
        board.spacing = style.room
        board.layOut(
            Place(
                width: bounds.width, isShort: traitCollection.verticalSizeClass == .compact, showsGlobe: showsGlobe, pad: pad))
        render()
    }

    var barHeight: Double {
        board.searchesEmoji || board.panel != nil || allowsBar && pad == nil && board.showsSuggestions ? board.metrics.barHeight : 0
    }

    /// A case goes on under the keys, and over them where there are no suggestions.
    private var chin: Double { Case.chin(style, board.metrics) }
    /// Where the keys begin.
    var keysTop: Double { barHeight > 0 ? barHeight : chin }
    var wholeHeight: Double { keysTop + board.metrics.keysHeight + chin }

    /// How high it is with these settings.
    public static func height(_ settings: Settings, isDark: Bool, metrics: Metrics, hasBar: Bool = false) -> Double {
        let chin = Case.chin(settings.style(dark: isDark), metrics)
        return metrics.keysHeight + (hasBar ? metrics.barHeight : chin) + chin
    }

    private var style: Style {
        (surprise.flatMap { board.settings.style($0) } ?? board.settings.style(dark: panelIsDark)).seen(inDark: panelIsDark)
    }

    /// The look for this time, where each time has another one.
    private var surprise: String?
    private static var lastSurprise: String?

    /// The keyboard opens, or the choice was made while it is open.
    public func chooseLook() {
        let chosen = board.settings.surprise(after: Self.lastSurprise)
        if chosen != nil { Self.lastSurprise = chosen }
        guard chosen != surprise else { return }
        surprise = chosen
        setNeedsLayout()
    }

    /// iOS's gray follows the phone and the app, not our settings.
    private var panelIsDark: Bool { hostIsDark || traitCollection.userInterfaceStyle == .dark }

    // MARK: Drawing

    /// The keys begin elsewhere, as in a look with a case. A letter that is held stays the one that was touched.
    private func keepTop() {
        let top = keysTop
        guard board.fingers.roomAbove != top else { return }
        board.fingers.roomAbove = top
        board.fingers.typeHeld()
    }

    private func render() {
        // Another look, which may have more or less space around its keys. The board lays them out anew, and calls this again.
        guard board.spacing == style.room || board.shown == nil else { return board.spacing = style.room }
        keepTop()
        guard isActive, !rests, let shown = board.shown, bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let (grid, metrics) = (board.grid, board.metrics)
        let (top, wanted) = (keysTop, wholeHeight)
        if height.constant != wanted { height.constant = wanted }
        theme = Theme(style, panelIsDark: drawsBoard ? nil : panelIsDark)
        caps.scale = max(traitCollection.displayScale, 1)
        // The keys lie on what iOS draws behind a keyboard, so no edge of ours shows. A clear view would get no touches.
        backgroundColor = drawsBoard && theme.style.housing == nil ? theme.board.ui : UIColor(white: theme.isDark ? 0 : 1, alpha: 0.004)
        cornerConfiguration = .corners(radius: .fixed(drawsBoard ? metrics.cornerRadius + 6 : 0))
        keysLayer.frame = CGRect(x: 0, y: top, width: bounds.width, height: metrics.keysHeight)
        let items = grid.rows.flatMap { $0 }
        while keys.count < items.count {
            let (layer, figure, print, small) = (CALayer(), CALayer(), CALayer(), CALayer())
            for part in [figure, print, small] { layer.addSublayer(part) }
            keysLayer.addSublayer(layer)
            keys.append((layer, figure, print, small, nil))
        }
        let area = Area(items.map(\.frame), metrics)
        var (shownCaps, figures): ([Cap], [CGImage?]) = ([], [])
        let outlines = outlines(of: items.map { ($0.key, $0.frame) }, in: area, on: board.engine.layer)
        let drawn = outlines.map(\.frame)
        for (place, key) in keys.enumerated() {
            key.layer.isHidden = place >= items.count
            guard place < items.count else { continue }
            let item = items[place]
            let cap = cap(for: board.face(of: item.key), key: item.key, frame: item.frame, in: area, on: board.engine.layer)
            shownCaps.append(cap)
            figures.append(cap.artisan == nil ? nil : caps.blank(of: cap))
            let frame = CGRect(drawn[place])
            if key.layer.bounds.size != frame.size || key.layer.position != CGPoint(x: frame.midX, y: frame.midY) {
                key.layer.bounds.size = frame.size
                key.layer.position = CGPoint(x: frame.midX, y: frame.midY)
            }
            if key.cap != cap {
                // An artisan key reaches over the edge of its place, in front of the keys around it.
                let (blank, isFigure) = (caps.blank(of: cap), cap.artisan != nil)
                (key.layer.contents, key.figure.contents) = isFigure ? (nil, blank) : (blank, nil)
                key.figure.frame = isFigure ? cap.picture : .zero
                key.layer.zPosition = isFigure ? 1 : 0
                let print = caps.print(of: cap)
                key.print.contents = print?.picture
                key.print.frame = print?.frame ?? .zero
                let small = caps.small(of: cap)
                key.small.contents = small?.picture
                key.small.frame = small?.frame ?? .zero
                keys[place].cap = cap
            }
        }
        let plate = plate(under: items.map(\.frame), in: area)
        shadow.frame = keysLayer.frame
        shadow.contents = shadowPicture(under: outlines, on: plate)
        showCase(around: plate, height: wanted)
        light.shrinks = !UIAccessibility.isReduceMotionEnabled
        light.use(
            grid, shown, caps: shownCaps, figures: figures, frames: drawn, plate: plate, holes: litHoles, theme: theme,
            shape: theme.style.form.shape(theme.style.material, metrics), settings: theme.style.light.played(
                reduceMotion: UIAccessibility.isReduceMotionEnabled, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled),
            size: CGSize(width: bounds.width, height: litHoles == nil ? top + metrics.keysHeight : wanted), top: top, scale: caps.scale)
        showPicking(items.map(\.key), drawn: drawn, radii: shownCaps.map(\.radius))
        showNotes(on: shownCaps, of: items.map(\.key))
        layGlobe(over: items)
        showBar(over: plate)
        showEmoji()
        rank()
        if kept.map({ $0.shown != shown || $0.theme != theme }) ?? true {
            if kept?.shown != shown, UIAccessibility.isVoiceOverRunning {
                UIAccessibility.post(notification: .layoutChanged, argument: nil)
            }
            kept = (shown, theme)
            trimLater()
        }
    }

    // MARK: Choosing a key

    /// Rings around the marked keys, in the gaps where there is room for them, otherwise on the keys' edge.
    private func showPicking(_ shown: [Key], drawn: [Rect], radii: [Double]) {
        rings.isHidden = picking == nil
        guard let picking else {
            rings.sublayers = nil
            return
        }
        rings.frame = keysLayer.frame
        let gap = Self.gap(between: drawn)
        // Two marked neighbors each keep to their half.
        let (width, out) = (2.4, min(max(gap / 2 - 0.2, 1), 4))
        // White is seen best among notes, and blue where the keys are white.
        let color = picking.uses.isEmpty || !theme.isDark ? tintColor! : .white
        var made: [CALayer] = []
        for (place, key) in shown.enumerated() {
            let name = Theme.name(of: key, on: board.engine.layer)
            keys[place].layer.opacity = picking.offers(name) ? 1 : 0.35
            guard picking.marked[name] != nil || picking.chosen == name else { continue }
            let frame = CGRect(drawn[place]).insetBy(dx: -out, dy: -out)
            // A line of the other brightness under the ring: it has to be seen on any color.
            for (grow, line, color) in [(0.6, width + 1.2, theme.isDark ? UIColor(white: 0, alpha: 0.55) : UIColor(white: 1, alpha: 0.8)), (0, width, color)] {
                let ring = CALayer()
                ring.frame = frame.insetBy(dx: -grow, dy: -grow)
                ring.cornerRadius = radii[place] + out + grow
                (ring.borderWidth, ring.borderColor) = (line, color.resolvedColor(with: traitCollection).cgColor)
                if color == .white, grow == 0 { (ring.shadowColor, ring.shadowOpacity, ring.shadowRadius, ring.shadowOffset) = (color.cgColor, 0.7, 6, .zero) }
                if picking.chosen == name, picking.tints, grow == 0 { ring.backgroundColor = color.withAlphaComponent(0.25).cgColor }
                made.append(ring)
            }
        }
        rings.sublayers = made
    }

    /// What the keys do besides a tap goes down with them when they are pressed.
    private func showNotes(on caps: [Cap], of shown: [Key]) {
        let uses = picking?.uses ?? [:]
        if uses.isEmpty {
            for note in notes { note.layer.removeFromSuperlayer() }
            return notes = []
        }
        while notes.count < keys.count {
            let layer = CALayer()
            keys[notes.count].layer.addSublayer(layer)
            notes.append((layer, nil))
        }
        for (place, cap) in caps.enumerated() {
            let name = Theme.name(of: shown[place], on: board.engine.layer)
            let note = uses[name].map { KeyNote(name: name, uses: $0, cap: cap, size: board.metrics.labelSize, scale: self.caps.scale) }
            guard notes[place].note != note else { continue }
            notes[place].note = note
            notes[place].layer.contents = note?.picture
            notes[place].layer.frame = CGRect(origin: .zero, size: cap.size)
        }
    }

    /// The narrowest one between two keys of a row.
    private static func gap(between drawn: [Rect]) -> Double {
        zip(drawn, drawn.dropFirst()).filter { abs($0.midY - $1.midY) < 1 }.map { $1.x - $0.x - $0.width }.min() ?? 0
    }

    private func pick(at point: CGPoint) {
        guard let picking, pickedAt == nil else { return }
        let at = CGPoint(x: point.x, y: point.y - keysTop)
        let near = board.grid.rows.joined().enumerated().first {
            CGRect($1.frame).insetBy(dx: -board.metrics.keyGap / 2, dy: -board.metrics.rowGap / 2).contains(at)
        }
        guard let near, picking.offers(Theme.name(of: near.element.key, on: board.engine.layer)) else { return }
        pickedAt = near.offset
        light.press(near.offset)
        sink(near.offset)
    }

    private func letGoOfPick(at point: CGPoint?) {
        guard let place = pickedAt else { return }
        pickedAt = nil
        rise(place)
        let items = Array(board.grid.rows.joined())
        guard let point, items.indices.contains(place) else { return }
        // A finger may slip a little, but one that went elsewhere changed its mind.
        let area = CGRect(items[place].frame).insetBy(dx: -board.metrics.keyGap, dy: -board.metrics.rowGap)
        guard area.contains(CGPoint(x: point.x, y: point.y - keysTop)) else { return }
        choose(place)
    }

    private func choose(_ place: Int) {
        let items = Array(board.grid.rows.joined())
        let middle = Area(items.map(\.frame), board.metrics).place(items[place].frame)
        picked?(Theme.name(of: items[place].key, on: board.engine.layer), CGPoint(x: middle.x, y: middle.y))
    }

    // MARK: Suggestions

    /// Words above the keys lie on the case, or on what iOS draws, not on our keys: a dark keyboard in a light app needs dark ones.
    private var reads: Theme { theme.reading }

    private func showBar(over plate: Case.Plate) {
        showSearch()
        showPanel()
        bar.isHidden = barHeight == 0 || board.showsEmoji || board.searchesEmoji || board.panel != nil
        // From the edge of the case, or the lowest of its waves, to the plate.
        let end = theme.style.housing == nil ? barHeight : keysTop + plate.frame.minY
        let above = theme.style.housing?.finish == .layers ? Case.waves : 0
        showKnob(from: above, to: end)
        guard !bar.isHidden else { return }
        bar.isUserInteractionEnabled = picking == nil
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: barHeight)
        bar.edge = barEdge
        var room = SuggestionBar.Room(above: above, waves: above)
        // In a case the words are in the middle of the metal above the keys.
        if theme.style.housing != nil, above == 0 { room.above = max(end - barHeight, 0) }
        if let knob { room.beside = bounds.width - knob.frame.minX }
        if pierced != nil {
            let core = CGSize(width: 24, height: 25)
            room.cover = cover(under: "word", height: end, core: core, soft: 11).map {
                SuggestionBar.Cover(picture: $0, size: CGSize(width: core.width + 22, height: end), beside: 19)
            }
        }
        bar.canRefuse = samples == nil && board.keepsRefusals
        bar.show(samples ?? board.suggestions, undo: board.undoable, theme: reads, metrics: board.metrics, room: room)
    }

    /// Pieces of the case that close holes, for as long as it is the same case.
    private var covers: [String: CGImage] = [:]
    private func cover(under what: String, top: Double = 0, height: Double, core: CGSize, soft: Double) -> CGImage? {
        if let made = covers[what] { return made }
        let made = Case.cover(from: housing.contents.map { $0 as! CGImage }, of: housing.bounds.size, top: top, height: height, core: core, soft: soft)
        covers[what] = made
        return made
    }

    // MARK: The knob

    private func showKnob(from above: Double, to end: Double) {
        // The words are gone for a moment only.
        knob?.isHidden = bar.isHidden
        guard !bar.isHidden || !theme.style.hasKnob else { return }
        guard theme.style.hasKnob else {
            knob?.letGo()
            dropStage()
            knob?.removeFromSuperview()
            volume?.leave()
            (knob, volume) = (nil, nil)
            return
        }
        let knob = knob ?? KnobView()
        if self.knob == nil {
            knob.turned = { [weak self] in self?.turn(to: $0, isDone: $1) }
            knob.asks = { [weak self] in self?.volume?.level }
            knob.ticks = { [weak self] in self?.haptics?.press(.character("")) }
            knob.grows = { [weak self] in self?.enlarge($0) }
            addSubview(knob)
            self.knob = knob
        }
        let share = KnobView.share(inRow: end - above)
        let reach = KnobView.ring * share + 6
        // Away from the edge, for a thumb that goes around it, and from the screw.
        let middle = CGPoint(x: bounds.width - board.metrics.sideInset - KnobView.ring * share - 11, y: (above + end) / 2)
        // Everything to the right of it is its own too.
        knob.frame = CGRect(x: middle.x - reach, y: 0, width: bounds.width - middle.x + reach, height: barHeight)
        knob.edge = barEdge
        knob.isUserInteractionEnabled = picking == nil
        if let knobStage, knobStage.bounds.size != bounds.size {
            // The phone was folded or turned with a finger on it.
            knob.letGo()
            dropStage()
        }
        knob.large = KnobView.Place(middle: CGPoint(x: reach - KnobStage.shift, y: middle.y + KnobStage.shift), share: KnobStage.share)
        // Where the keyboard is one picture, the knob is part of it.
        knob.isAccessibilityElement = picking == nil && !isAccessibilityElement
        let core = 2 * (KnobView.ring * share + 2)
        // Not past the case above it, nor onto the plate below.
        let high = min(core + 10, end - above - 1)
        let closes = pierced == nil ? nil : cover(under: "knob", top: middle.y - high / 2, height: high, core: CGSize(width: core, height: core), soft: 5)
        knob.show(
            KnobView.Place(middle: CGPoint(x: reach, y: middle.y), share: share), on: theme.board, light: theme.style.light, closes: closes, scale: caps.scale)
    }

    private func dropStage() {
        knobStage?.removeFromSuperview()
        knobStage = nil
        knob?.alpha = 1
    }

    /// A finger holds the knob: the keyboard goes out of focus, and the knob gets the room it needs.
    private func enlarge(_ isLarge: Bool) {
        guard let knob else { return }
        guard isLarge else {
            let old = knobStage
            old?.hide { [weak self, weak old] in
                guard let self, let old, old === knobStage, !knob.isLarge else { return }
                dropStage()
            }
            return
        }
        let stage = knobStage ?? KnobStage()
        knobStage = stage
        stage.frame = bounds
        addSubview(stage)
        guard var place = knob.shown else { return }
        place.middle = knob.convert(place.middle, to: self)
        stage.show(
            from: place, on: theme.board, light: theme.style.light, isDark: theme.isDark, shape: housing.contents.map { $0 as! CGImage }, level: knob.level, scale: caps.scale)
        knob.twin = stage.knob
        // Clear, but not to iOS: with no alpha at all, the next touch on it would go to the word behind.
        knob.alpha = 0.02
    }

    /// Once typing pauses.
    func findVolume() async {
        guard movesVolume, !rests, knob != nil, volume == nil else { return }
        await SystemVolume.load()
        // Making it takes a moment too. While a finger is down that waits for the next pause.
        guard isActive, !rests, knob != nil, volume == nil, touches.isEmpty else { return }
        volume = SystemVolume(in: self)
        // It may learn the volume a little later than it is there.
        try? await Task.sleep(for: .milliseconds(200))
        if let level = volume?.level, let knob, !knob.isHeld { knob.turn(to: level) }
    }

    private func turn(to level: Double, isDone: Bool) {
        guard isActive else { return }
        volume?.set(level, isDone: isDone)
        guard litHoles != nil, let knob else { return }
        // The holes show how loud it is, where the words were.
        light.show(level: level, end: knob.frame.minX)
        bar.stepsAside = true
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(wordsReturn), object: nil)
        perform(#selector(wordsReturn), with: nil, afterDelay: 0.9)
    }

    @objc private func wordsReturn() { bar.stepsAside = false }

    private var barEdge: Double { board.showsTools ? SuggestionBar.lowEdge : SuggestionBar.highEdge }

    /// The bar and the list of an open panel. The calculator's keys are keys like all others.
    private func showPanel() {
        guard let panel = board.panel, !board.showsEmoji else {
            panelBar?.removeFromSuperview()
            clipboard?.removeFromSuperview()
            (panelBar, clipboard) = (nil, nil)
            return
        }
        let bar = panelBar ?? PanelBar()
        if panelBar == nil {
            bar.close = { [weak self] in
                self?.clicks()
                self?.board.open(nil)
            }
            bar.pick = { [weak self] in self?.write($0) }
            addSubview(bar)
            panelBar = bar
        }
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: barHeight)
        bar.show(panel, board.calculator, theme: reads, metrics: board.metrics)
        guard panel == .clipboard else {
            clipboard?.removeFromSuperview()
            clipboard = nil
            return
        }
        let list = clipboard ?? ClipboardPanel()
        if clipboard == nil {
            list.pick = { [weak self] in self?.write($0) }
            list.pin = { [weak self] in self?.pinClip($0) }
            list.delete = { [weak self] in self?.deleteClip($0) }
            addSubview(list)
            clipboard = list
        }
        // The cards have room above and below, so that they begin and end where keys would.
        list.frame = clipboardFrame.offsetBy(dx: 0, dy: keysTop).insetBy(dx: 0, dy: -ClipboardPanel.apart)
        list.show(clips, theme: theme, metrics: board.metrics)
    }

    private func write(_ text: String) {
        guard isActive else { return }
        clicks()
        haptics?.press(.character(""))
        board.write(text)
        schedule()
    }

    private func pick(_ choice: SuggestionBar.Choice, at time: Double) {
        guard isActive else { return }
        let start = CACurrentMediaTime()
        switch choice {
        case .word(let suggestion): board.accept(suggestion, at: time)
        case .undo(let original): board.undoCorrection(to: original, at: time)
        case .refuse(let suggestion):
            board.refuse(suggestion)
            refused()
        case .cancel: break
        }
        schedule()
        measured?(CACurrentMediaTime() - start)
    }

    private static let ranking = DispatchQueue(label: "dev.savianu.keyboard.ranking", qos: .userInteractive)
    private var isRanking = false

    /// One at a time, and always the latest: letters typed meanwhile are ranked together.
    private func rank() {
        guard !isRanking, let job = board.suggestionJob() else { return }
        isRanking = true
        Self.ranking.async { [weak self] in
            var job = job
            job.run()
            let done = job
            let ahead = job.rereading()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRanking = false
                let start = CACurrentMediaTime()
                self.board.finish(done)
                self.measured?(CACurrentMediaTime() - start)
                self.read(ahead)
            }
        }
    }

    private static let reading = DispatchQueue(label: "dev.savianu.keyboard.reading", qos: .userInitiated)
    private var isReading = false
    private var toRead: Rereading?

    /// The sentence model reads what a space would ask it. On a queue of its own, as the ranking of the next letter must not wait for
    /// it, and only the latest: a letter more makes another sentence.
    private func read(_ next: Rereading?) {
        toRead = next
        guard !isReading, var now = next else { return }
        toRead = nil
        isReading = true
        Self.reading.async { [weak self] in
            now.run()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isReading = false
                self.read(self.toRead)
            }
        }
    }

    /// What the keys stand on. It goes on under the list of what was copied, where there are no keys.
    private func plate(under frames: [Rect], in area: Area) -> Case.Plate {
        let (form, metrics) = (theme.style.form, board.metrics)
        let room = board.panel == .clipboard ? [clipboardFrame] : []
        let drawn = frames.map { form.drawn($0, metrics, narrowest: area.narrowest) }
        return Case.plate(
            under: frames.map(CGRect.init) + room, drawn: drawn.map(CGRect.init) + room, keyRadius: form.radius(area.usual(form), usual: area.usual(form), metrics),
            style: theme.style, metrics: metrics, in: keysLayer.bounds)
    }

    /// Where all keys are: how large a letter's key is, and the place of each among them, for colors that run across.
    private struct Area {
        var narrowest = 40.0
        private var (left, width, top, height) = (0.0, 1.0, 0.0, 1.0)
        private let metrics: Metrics

        init(_ frames: [Rect], _ metrics: Metrics) {
            self.metrics = metrics
            guard let first = frames.first else { return }
            narrowest = min(frames.map(\.width).min() ?? first.width, metrics.keyHeight * 1.9)
            let right = frames.map { $0.x + $0.width }.max() ?? 1
            left = frames.map(\.x).min() ?? 0
            width = max(right - left, 1)
            top = metrics.topInset + metrics.shortRowsHeight
            height = max(metrics.keysHeight - top - metrics.bottomInset, 1)
        }

        /// 0 to 1 among the letters, less than 0 in the rows above them.
        func place(_ frame: Rect) -> (x: Double, y: Double) { ((frame.midX - left) / width, (frame.midY - top) / height) }

        /// How high the key of a letter is drawn.
        func usual(_ form: KeyForm) -> Double {
            form.drawn(Rect(x: 0, y: 0, width: narrowest, height: metrics.keyHeight), metrics, narrowest: narrowest).height
        }
    }

    private func showCase(around plate: Case.Plate, height: Double) {
        housing.isHidden = theme.style.housing == nil
        defer { showHoles(around: plate, height: height) }
        guard let made = theme.style.housing else { return (housing.contents, cased) = (nil, nil) }
        let size = CGSize(width: bounds.width, height: height)
        // Emoji lie on the case itself, which looks the same without the keys.
        let around = board.showsEmoji ? cased?.plate : Case.Plate(frame: plate.frame.offsetBy(dx: 0, dy: keysTop), radius: plate.radius)
        housing.frame = CGRect(origin: .zero, size: size)
        // They would look out from behind whatever else is above the keys.
        let hasRoom = !board.showsEmoji && !board.searchesEmoji && board.panel == nil
        let frames = hasRoom ? around.map { Case.screws(made, $0, width: size.width) } ?? [] : []
        for (place, screw) in screws.enumerated() {
            screw.isHidden = !frames.indices.contains(place)
            if !screw.isHidden { (screw.contents, screw.frame) = (Case.screw, frames[place]) }
        }
        let wanted = Cased(housing: made, plate: around, size: size)
        guard cased != wanted else { return }
        cased = wanted
        covers = [:]
        housing.contents = Case.picture(made, size: size, around: around, radius: board.metrics.cornerRadius + 9)
    }

    /// Those the light goes through, if it may.
    private var litHoles: Holes? { theme.style.housing?.lightsHoles == true ? pierced?.holes : nil }

    private func showHoles(around plate: Case.Plate, height: Double) {
        guard let made = theme.style.housing, made.showsHoles, !board.showsEmoji else {
            for layer in holes { layer.removeFromSuperlayer() }
            return (holes, pierced) = ([], nil)
        }
        let wanted = Holes(
            size: CGSize(width: bounds.width, height: height), radius: board.metrics.cornerRadius + 9, plate: plate.frame.offsetBy(dx: 0, dy: keysTop),
            plateRadius: plate.radius, isOpenAbove: !board.searchesEmoji && board.panel == nil, isDark: made.color.luminance < 0.18)
        if let pierced, pierced == (wanted, made.color, caps.scale) { return }
        pierced = (wanted, made.color, caps.scale)
        let pictures = Case.pictures(of: wanted, in: made.color, scale: caps.scale)
        while holes.count < pictures.count {
            holes.append(CALayer())
            housing.insertSublayer(holes[holes.count - 1], at: 0)
        }
        for (layer, made) in zip(holes, pictures) { (layer.frame, layer.contents) = (made.frame, made.picture) }
    }

    /// From under the tools to the end of the last row, seen from the first of the keys.
    private var clipboardFrame: CGRect {
        let metrics = board.metrics
        let above = metrics.topInset + (board.showsTools ? metrics.shortHeight + metrics.rowGap : 0)
        return CGRect(
            x: metrics.sideInset, y: above, width: bounds.width - 2 * metrics.sideInset,
            height: metrics.keysHeight - above - metrics.bottomInset)
    }

    /// What is drawn for each key, and how round it is.
    private struct Outline: Equatable {
        var frame: Rect
        var radius: Double
    }

    private func outlines(of keys: [(key: Key, frame: Rect)], in area: Area, on layer: KeyboardLayer) -> [Outline] {
        keys.map { outline(of: Theme.name(of: $0.key, on: layer), $0.frame, in: area) }
    }

    private func outline(of name: String, _ frame: Rect, in area: Area) -> Outline {
        let form = theme.style.form
        let drawn = form.drawn(frame, board.metrics, narrowest: area.narrowest)
        let radius = form.radius(drawn.height, usual: area.usual(form), board.metrics)
        return Outline(frame: drawn, radius: theme.style.artisan(on: name) == nil ? radius : max(radius, Artisan.radius(drawn.height)))
    }

    private func shadowPicture(under outlines: [Outline], on plate: Case.Plate) -> CGImage? {
        let frames = outlines.map { CGRect($0.frame) }
        if let made = shadows.first(where: { $0.frames == frames && $0.plate == plate && $0.theme == theme }) { return made.picture }
        let picture = Case.shadow(
            of: outlines.map { (CGRect($0.frame), $0.radius) }, on: plate, size: shadow.bounds.size, theme: theme)
        shadows = shadows.suffix(2).filter { $0.theme == theme } + [(frames, plate, theme, picture)]
        return picture
    }

    private func cap(for face: KeyFace, key: Key, frame: Rect, in area: Area, on layer: KeyboardLayer) -> Cap {
        let (style, metrics) = (theme.style, board.metrics)
        let name = Theme.name(of: key, on: layer)
        let (form, artisan) = (style.form, style.artisan(on: name))
        let (shape, share) = (form.shape(style.material, metrics), metrics.share(frame.height))
        let outline = outline(of: name, frame, in: area)
        let drawn = outline.frame
        var face = face
        // Nothing is written on a figure, as on real ones.
        if artisan != nil { (face.content, face.hint, face.corner) = (.none, nil, nil) }
        let colors = colors(of: key, on: layer, at: area.place(frame))
        let top = CGSize(width: drawn.width - 2 * shape.side, height: drawn.height - shape.top - shape.bottom)
        var (letterSize, labelSize) = (metrics.letterSize * share * form.printSize, metrics.labelSize * (1 + share) / 2 * (1 + form.printSize) / 2)
        // Room for what the key does besides.
        let room = artisan == nil ? picking?.uses[name].flatMap {
            KeyNote.room(for: $0, on: key, height: top.height, letterSize: letterSize, labelSize: labelSize, isRound: form == .circle)
        } : nil
        if let room { if key.isInput { letterSize *= room.size } else { labelSize *= room.size } }
        return Cap(
            size: CGSize(width: drawn.width, height: drawn.height),
            print: Print(face, letterSize: letterSize, labelSize: labelSize, top: top, style: style, rises: room?.rises ?? 0),
            isDimmed: face.isDimmed, colors: colors, opacity: Look.opacity(style.material), form: form,
            shape: shape, isDark: theme.isDark, radius: outline.radius, artisan: artisan,
            smiles: key.action == .space && style.housing?.smiles == true && drawn.width > (face.corner == nil && picking?.uses[name] == nil ? 60 : 170))
    }

    /// The tool whose panel is open, and the equals sign, stand out.
    private func colors(of key: Key, on layer: KeyboardLayer, at place: (x: Double, y: Double)) -> KeyColors {
        guard board.openTool.map({ KeyTool(key) == $0 }) ?? false || board.panel != nil && key.action == .character("=") else {
            return theme.colors(of: key, on: layer, x: place.x, y: place.y)
        }
        return theme.keys["return"] ?? KeyColors(cap: theme.letters.legend.mixed(with: theme.letters.cap, 0.08), legend: theme.letters.cap)
    }

    /// Prepares the emoji once in the life of the process, off the main thread, so that their key never waits.
    private static var emojiAreWarm = false

    private func warmEmoji() {
        guard !Self.emojiAreWarm else { return }
        Self.emojiAreWarm = true
        Task.detached(priority: .utility) { EmojiPanel.warmUp() }
    }

    /// Once typing pauses: draws what shift and the number key will show, and lets go of pictures no longer needed.
    private func trimLater(after delay: Double = 0.4) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(trim), object: nil)
        perform(#selector(trim), with: nil, afterDelay: delay)
    }

    @objc private func trim() {
        guard !rests else { return }
        let start = CACurrentMediaTime()
        var wanted = keys.filter { !$0.layer.isHidden }.compactMap(\.cap)
        // With little memory left, what is made ahead would only be taken away again.
        for layer in light.memoryLeft() > LightPlayer.room.begins ? [KeyboardLayer.letters, .numbers] : [] {
            let area = Area(board.keys(on: layer).map(\.frame), board.metrics)
            for item in board.keys(on: layer) {
                var face = board.face(of: item.key, on: layer)
                wanted.append(cap(for: face, key: item.key, frame: item.frame, in: area, on: layer))
                guard layer == .letters, case .character(let value) = item.key.action, value.count == 1 else { continue }
                for text in [value, value.uppercased()] {
                    face.content = .letter(text)
                    wanted.append(cap(for: face, key: item.key, frame: item.frame, in: area, on: layer))
                }
            }
        }
        for layer in [KeyboardLayer.letters, .numbers] {
            let items = board.keys(on: layer)
            let frames = items.map(\.frame)
            guard board.panel == nil, !frames.isEmpty else { continue }
            let area = Area(frames, board.metrics)
            let outlines = outlines(of: items.map { ($0.key, $0.frame) }, in: area, on: layer)
            _ = shadowPicture(under: outlines, on: plate(under: frames, in: area))
        }
        for cap in wanted where !caps.has(cap) {
            _ = caps.blank(of: cap)
            _ = caps.print(of: cap)
            _ = caps.small(of: cap)
            // A few at a time: a finger may land any moment.
            if CACurrentMediaTime() - start > 0.004 { return trimLater(after: 0.02) }
        }
        caps.keep(Set(wanted))
        warmEmoji()
        if movesVolume, knob != nil, volume == nil { Task { [weak self] in await self?.findVolume() } }
    }

    // MARK: Feedback

    func show(_ feedback: Fingers.Feedback) {
        switch feedback {
        case .pressed(let row, let key):
            clicks()
            haptics?.press(board.grid.rows[row][key].key.action)
            light(row, key)
        case .moved(let row, let key): light(row, key)
        case .choices(let open):
            withoutActions {
                choices.show(
                    open, theme: theme, metrics: board.metrics, top: keysTop, scale: traitCollection.displayScale)
            }
        case .cursor(let isMoving):
            // The letters step back while the space bar moves the cursor.
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.15)
            for key in keys { key.layer.opacity = isMoving ? 0.45 : 1 }
            light.layer.opacity = isMoving ? 0.45 : 1
            CATransaction.commit()
        case .deleted:
            clicks()
            haptics?.press(.delete)
        case .repeated:
            clicks()
            haptics?.press(.emoji)
        }
    }

    private func light(_ row: Int, _ key: Int) {
        let place = board.grid.rows.prefix(row).reduce(0) { $0 + $1.count } + key
        guard keys.indices.contains(place) else { return }
        light.press(place)
        if let current = touches.first(where: { $0.value.id == lastTouch })?.key {
            if let before = touches[current]?.key, before != place { rise(before) }
            touches[current]?.key = place
        }
        sink(place)
    }

    private var isUnlit: Bool { theme.style.light.press == .off || theme.style.light.strength <= 0 || light.isShort }

    /// The key goes down at once, and without light it brightens instead.
    private func sink(_ place: Int) {
        let layer = keys[place].layer
        withoutActions {
            if light.shrinks, layer.bounds.width > 0 {
                let (width, height) = (layer.bounds.width, layer.bounds.height)
                // One sees an artisan key from the front, so it goes down instead of away.
                layer.transform = keys[place].cap?.artisan != nil
                    ? CATransform3DMakeTranslation(0, LightPlayer.sinking * LightPlayer.travel, 0)
                    : CATransform3DMakeScale(1 - 2 * LightPlayer.sinking / width, 1 - 2 * LightPlayer.sinking / height, 1)
            }
            guard isUnlit else { return }
            flash.frame = layer.frame
            flash.cornerRadius = keys[place].cap?.radius ?? 0
            flash.backgroundColor = (theme.isDark ? UIColor.white : .black).cgColor
        }
        guard isUnlit else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue, fade.duration) = (0.24, 0, 0.25)
        flash.add(fade, forKey: "flash")
    }

    private func rise(_ place: Int) {
        guard keys.indices.contains(place), !CATransform3DIsIdentity(keys[place].layer.transform) else { return }
        light.rise(place)
        CATransaction.begin()
        CATransaction.setAnimationDuration(LightPlayer.rising)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        keys[place].layer.transform = CATransform3DIdentity
        CATransaction.commit()
    }

    private func withoutActions(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    // MARK: Touches

    override public func touchesBegan(_ new: Set<UITouch>, with event: UIEvent?) {
        // Going away takes a moment, and the field must not be touched any more. Between the buttons of the emoji there are no keys.
        guard isActive else { return }
        // Whatever iOS said about the app, a keyboard that is touched is seen.
        if isAway || rests { come() } else { isNewest() }
        guard !board.showsEmoji else { return }
        if picking != nil { return new.first.map { pick(at: $0.location(in: self)) } ?? () }
        let start = CACurrentMediaTime()
        for touch in new.sorted(by: { $0.timestamp < $1.timestamp }) {
            let at = touch.location(in: self)
            // The bar above the keys is not theirs, apart from its lowest part: thumbs land a little high.
            guard at.y > keysTop - barEdge else { continue }
            lastTouch += 1
            touches[touch] = (lastTouch, nil)
            board.fingers.land(lastTouch, x: at.x, y: at.y - keysTop, at: touch.timestamp)
        }
        schedule()
        measured?(CACurrentMediaTime() - start)
    }

    override public func touchesMoved(_ moved: Set<UITouch>, with event: UIEvent?) {
        for touch in moved {
            guard let known = touches[touch] else { continue }
            let at = touch.location(in: self)
            let last = lastTouch
            lastTouch = known.id
            board.fingers.move(known.id, x: at.x, y: at.y - keysTop, at: touch.timestamp)
            lastTouch = last
        }
        schedule()
    }

    override public func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
        if pickedAt != nil { return letGoOfPick(at: ended.first?.location(in: self)) }
        let start = CACurrentMediaTime()
        for touch in ended.sorted(by: { $0.timestamp < $1.timestamp }) {
            guard let known = touches.removeValue(forKey: touch) else { continue }
            let at = touch.location(in: self)
            board.fingers.lift(known.id, x: at.x, y: at.y - keysTop, at: touch.timestamp)
            if let key = known.key {
                rise(key)
                haptics?.release()
            }
        }
        schedule()
        measured?(CACurrentMediaTime() - start)
    }

    override public func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
        letGoOfPick(at: nil)
        for touch in cancelled {
            guard let known = touches.removeValue(forKey: touch) else { continue }
            board.fingers.cancel(known.id)
            if let key = known.key { rise(key) }
        }
        schedule()
    }

    /// Holding a key and repeating delete wait here for their moment.
    private func schedule() {
        timer?.invalidate()
        timer = nil
        if board.awaitsApp {
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(checkApp), object: nil)
            perform(#selector(checkApp), with: nil, afterDelay: 0.3)
        }
        guard let deadline = board.fingers.deadline else { return }
        let wait = deadline - ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: max(wait, 0.001), target: self, selector: #selector(due), userInfo: deadline, repeats: false)
        timer.tolerance = 0
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The app had time to take a correction, or to refuse it.
    @objc private func checkApp() { if isActive { board.checkApp() } }

    /// If we were busy, the finger may have lifted meanwhile: its touch is let in first.
    @objc private func due(_ timer: Timer) {
        let now = ProcessInfo.processInfo.systemUptime
        if let deadline = timer.userInfo as? Double, now - deadline > 0.05 {
            let later = Timer(timeInterval: 0.02, target: self, selector: #selector(tick), userInfo: nil, repeats: false)
            RunLoop.main.add(later, forMode: .common)
            self.timer = later
        } else {
            tick()
        }
    }

    @objc private func tick() {
        board.fingers.tick(ProcessInfo.processInfo.systemUptime)
        schedule()
    }

    // MARK: Globe

    /// The globe has to be a real control: iOS shows the list of keyboards from the touch itself.
    /// - Parameter target: not kept alive by this: it is the controller, which owns this view.
    /// - Parameter list: `handleInputModeList(from:with:)`, or a stand-in for it.
    public func setGlobe(_ target: AnyObject, _ list: Selector) {
        guard globeButton == nil else { return }
        let button = UIControl()
        // iOS passes no touches to a fully clear view of a keyboard.
        button.backgroundColor = UIColor(white: 0, alpha: 0.001)
        (globeTarget, listKeyboards) = (target, list)
        button.addTarget(self, action: #selector(globeDown), for: .touchDown)
        button.addTarget(self, action: #selector(globeTouched), for: .allTouchEvents)
        button.addTarget(self, action: #selector(globeUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        button.accessibilityLabel = String(localized: "Next keyboard")
        addSubview(button)
        globeButton = button
        setNeedsLayout()
    }

    private func layGlobe(over items: [(key: Key, frame: Rect)]) {
        guard let globeButton else { return }
        let item = items.first { $0.key.action == .nextKeyboard }
        globeButton.isHidden = item == nil || board.showsEmoji
        guard let frame = item?.frame else { return }
        // All of the ground nearest to it, down to the edge.
        var area = CGRect(frame).insetBy(dx: -board.metrics.keyGap / 2, dy: -board.metrics.rowGap / 2).offsetBy(dx: 0, dy: keysTop)
        area.size.height = max(bounds.height - area.minY, area.height)
        globeButton.frame = area
    }

    private var globePlace: Int? { board.grid.rows.joined().map(\.key.action).firstIndex(of: .nextKeyboard) }

    @objc private func globeDown() {
        board.fingers.cancelAll()
        clicks()
        haptics?.press(.nextKeyboard)
        guard let place = globePlace else { return }
        light.press(place)
        sink(place)
    }

    /// Where Apple's keyboard may be split, iOS's switch to the next keyboard can end the app being typed in: iikb and Hex met it
    /// on iOS 27.2. There the lift is not passed on, so a tap opens the list of keyboards, which is safe. The button for stickers
    /// always opens it: a tap goes to the next keyboard, which may be another than Apple's emoji.
    @objc private func globeTouched(_ button: UIControl, with event: UIEvent) {
        if let touch = event.touches(for: button)?.first {
            let isOn = button.bounds.contains(touch.location(in: button))
            if touch.phase == .began { leftGlobe = false }
            if touch.phase == .moved, !isOn { leftGlobe = true }
            if board.posture == .openTurned || button !== globeButton, touch.phase == .ended, isOn, !leftGlobe { return }
        }
        _ = globeTarget?.perform(listKeyboards, with: button, with: event)
    }

    @objc private func globeUp() { globePlace.map(rise) }

    // MARK: Emoji

    private func showEmoji() {
        let start = CACurrentMediaTime()
        let isNew = emoji == nil && board.showsEmoji
        defer {
            if isNew {
                emoji?.layoutIfNeeded()
                // The drawing is part of the wait.
                if openedEmoji != nil { CATransaction.flush() }
                openedEmoji?(CACurrentMediaTime() - start)
            }
        }
        guard board.showsEmoji else {
            if emoji != nil { light.keepMoving() }
            emoji?.removeFromSuperview()
            emoji = nil
            for layer in [keysLayer, shadow, light.layer] { layer.isHidden = false }
            return
        }
        for layer in [keysLayer, shadow, light.layer] { layer.isHidden = true }
        light.stop(forgets: true)
        let panel = emoji ?? EmojiPanel(history: board.emojiHistory, scale: traitCollection.displayScale)
        if emoji == nil {
            panel.pick = { [weak self] in self?.type(emoji: $0, base: $1) }
            panel.delete = { [weak self] in
                self?.clicks()
                self?.board.deleteBackward()
            }
            panel.close = { [weak self] in
                self?.clicks()
                self?.board.showsEmoji = false
            }
            panel.search = { [weak self] in
                self?.clicks()
                self?.board.searchEmoji(true)
            }
            panel.stickers.addTarget(self, action: #selector(globeTouched), for: .allTouchEvents)
            panel.stickers.addAction(UIAction { [weak self] _ in self?.clicks() }, for: .touchDown)
            addSubview(panel)
            emoji = panel
        }
        panel.stickers.isHidden = !offersStickers
        panel.frame = bounds
        panel.use(reads, metrics: board.metrics)
    }

    private func type(emoji: String, base: String?) {
        clicks()
        haptics?.press(.character(""))
        board.type(emoji: emoji, base: base)
    }

    private func showSearch() {
        guard board.searchesEmoji else {
            searchBar?.removeFromSuperview()
            searchBar = nil
            return
        }
        let search = searchBar ?? EmojiSearchBar(scale: traitCollection.displayScale)
        if searchBar == nil {
            search.pick = { [weak self] in self?.type(emoji: $0, base: nil) }
            search.close = { [weak self] in
                self?.clicks()
                self?.board.searchEmoji(false)
            }
            addSubview(search)
            searchBar = search
        }
        search.frame = CGRect(x: 0, y: 0, width: bounds.width, height: barHeight)
        search.show(board.emojiQuery, history: board.emojiHistory, theme: reads, metrics: board.metrics)
    }

    // MARK: VoiceOver

    override public var accessibilityElements: [Any]? {
        get {
            if let emoji { return [emoji] }
            guard let shown = board.shown else { return nil }
            if elements?.shown != shown || elements?.top != keysTop {
                // iOS has its own button there, but not where a key is only chosen.
                let keys = board.grid.rows.joined().enumerated().filter { $1.key.action != .nextKeyboard || picking != nil }.map { place, item in
                    KeyElement(
                        item.key, place: place, frame: CGRect(item.frame).offsetBy(dx: 0, dy: keysTop), on: board.engine.layer, in: self)
                }
                elements = (shown, keysTop, keys)
            }
            let words: [Any] = bar.isHidden || picking != nil ? [] : ([bar.undo] + bar.slots).filter { $0.choice != nil } + [knob].compactMap(\.self)
            return words + [searchBar, panelBar].compactMap(\.self) + (elements?.keys ?? []) + [clipboard].compactMap(\.self) + [globeButton].compactMap { $0?.isHidden == false ? $0 : nil }
        }
        set {}
    }

    /// Types a key without a finger on it. False when another key took its place meanwhile.
    func press(_ element: KeyElement) -> Bool {
        let place = element.place
        guard isActive, let (key, frame) = Array(board.grid.rows.joined()).dropFirst(place).first, key == element.key else { return false }
        if let picking {
            guard picking.offers(element.name) else { return false }
            choose(place)
            return true
        }
        let now = ProcessInfo.processInfo.systemUptime
        lastTouch += 1
        board.fingers.land(lastTouch, x: frame.midX, y: frame.midY, at: now)
        board.fingers.lift(lastTouch, x: frame.midX, y: frame.midY, at: now)
        rise(place)
        schedule()
        return true
    }

    // MARK: Coming and going

    /// Those that came up and are still there. iOS keeps one keyboard for each app somebody typed in, all in one process.
    private static let living = NSHashTable<KeyboardView>.weakObjects()
    public static var alive: Int { living.allObjects.count }
    /// Those that still have their pictures. More than one: iOS didn't say that the others went.
    public static var awake: Int { living.allObjects.count { !$0.rests } }
    /// How often this process made something for the light to be drawn on.
    public static var lightsMade: Int { LightPlayer.canvasesMade }
    /// Its app went away with the keyboard open: nobody sees it.
    public var isAway = false {
        didSet {
            guard isAway else { return }
            wakeTheOneBefore()
            restSoon()
        }
    }
    /// It has given back all its pictures, until it comes again.
    private(set) var rests = false

    /// The keyboard goes away: nothing may move or run until it is back.
    public func leave() {
        board.leave()
        toRead = nil
        timer?.invalidate()
        timer = nil
        touches = [:]
        // It lights the holes once more.
        knob?.letGo()
        dropStage()
        light.stop(forgets: true)
        bar.letGo()
        haptics?.stop(for: self)
        withoutActions {
            choices.layer.isHidden = true
            for key in keys {
                key.layer.transform = CATransform3DIdentity
                key.layer.opacity = 1
            }
            light.layer.opacity = 1
        }
        isActive = false
        wakeTheOneBefore()
        restSoon()
    }

    /// The next keyboard may come before this one goes. A moment later, so that nobody sees it go blank on its way out.
    private func restSoon() {
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !isSeen, Self.living.allObjects.contains(where: \.isSeen) else { return }
            rest()
        }
    }

    public func come() {
        (isActive, isAway, rests) = (true, false, false)
        Self.living.add(self)
        isNewest()
        // Only the one that is seen has pictures. With those of every app, iOS ended the keyboard in the middle of a word.
        for other in Self.living.allObjects where other !== self && !other.isSeen { other.rest() }
        restOthers()
        setNeedsLayout()
        light.keepMoving()
    }

    /// iOS may not say that a keyboard went. When little memory is left, those that came before this one rest too, a moment later, as they
    /// may still be on their way out. A touch, or their app, wakes them.
    private func restOthers() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, isSeen, light.memoryLeft() < Self.fewLeft else { return }
            for other in Self.living.allObjects where other.came < came { other.rest() }
        }
    }

    /// In megabytes. All keyboards usually have 130 left.
    private static let fewLeft = 60.0
    private func isNewest() {
        guard came != Self.comings || came == 0 else { return }
        Self.comings += 1
        came = Self.comings
    }

    /// The newest one went. Another that iOS never said had gone may be the one that is seen now, and it must not be blank.
    private func wakeTheOneBefore() {
        guard came == Self.comings, let next = Self.living.allObjects.filter(\.isSeen).max(by: { $0.came < $1.came }), next.rests else { return }
        next.come()
    }

    /// The order in which they came.
    private static var comings = 0
    private var came = 0
    private var trimmed = -Double.infinity

    /// What takes memory besides the keys, for the note about it: in the one that is seen.
    public static var openNow: Set<Health.Part> { living.allObjects.filter(\.isSeen).max { $0.came < $1.came }?.openParts ?? [] }

    var openParts: Set<Health.Part> {
        var parts: Set<Health.Part> = []
        if light.hasCanvas { parts.insert(.light) }
        if board.showsEmoji || board.searchesEmoji { parts.insert(.emoji) }
        if board.panel == .clipboard { parts.insert(.clipboard) }
        if board.panel == .calculator { parts.insert(.calculator) }
        if knobStage != nil { parts.insert(.volume) }
        return parts
    }

    private var isSeen: Bool { isActive && !isAway }

    private func rest() {
        guard !rests else { return }
        rests = true
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(trim), object: nil)
        withoutActions {
            for (place, key) in keys.enumerated() {
                for layer in [key.layer, key.figure, key.print, key.small] { layer.contents = nil }
                keys[place].cap = nil
            }
            for layer in holes { layer.removeFromSuperlayer() }
            (housing.contents, shadow.contents) = (nil, nil)
        }
        (caps, shadows, covers, holes, pierced, cased, kept) = (Caps(), [], [:], [], nil, nil, nil)
        emoji?.removeFromSuperview()
        emoji = nil
        knob?.letGo()
        dropStage()
        volume?.leave()
        volume = nil
        light.rest()
    }

    /// Memory is short: whatever can be drawn again goes.
    public func trimMemory() {
        guard isSeen else { return rest() }
        // iOS can warn a hundred times a second.
        let now = CACurrentMediaTime()
        guard now - trimmed >= 1 || light.mustGo else { return }
        trimmed = now
        caps.keep(Set(keys.filter { !$0.layer.isHidden }.compactMap(\.cap)))
        // The one that is seen stays: to draw it again would take more.
        shadows = shadows.filter { $0.picture === shadow.contents as AnyObject? }
        light.trimMemory()
        restOthers()
    }

    /// How many keys show what they do.
    var notesShown: Int { notes.count { $0.layer.contents != nil && !$0.layer.isHidden } }
    func shownCap(_ name: String) -> Cap? {
        board.grid.rows.joined().map(\.key).firstIndex { Theme.name(of: $0, on: board.engine.layer) == name }.flatMap { keys[$0].cap }
    }
    var lightIsPlaying: Bool { light.isPlaying }
    /// What the pictures of the keys, the plate and the case take in memory.
    var pictureBytes: Int {
        let whole = shadows.map(\.picture) + ([housing] + holes).map { $0.contents.map { $0 as! CGImage } } + covers.values.map(Optional.some)
        return caps.bytes + whole.compactMap(\.self).reduce(0) { $0 + $1.bytesPerRow * $1.height }
    }
    var lightHasCanvas: Bool { light.hasCanvas }
    var lightCanvas: AnyObject? { light.shownCanvas }
    /// For tests: how long its pictures stay after the last light.
    var lightPatience: Double {
        get { light.patience }
        set { light.patience = newValue }
    }
    /// For tests: how much iOS would still allow.
    var memoryLeft: () -> Double {
        get { light.memoryLeft }
        set { light.memoryLeft = newValue }
    }
    var shownHoles: Holes? { pierced?.holes }
    var shownKnob: KnobView? { knob }
    var shownScrews: [CGRect] { screws.filter { !$0.isHidden }.map(\.frame) }
    var lightWatch: LightWatch {
        get { light.watch }
        set { light.watch = newValue }
    }

    /// Pictures of the light so far, how many of them came late, and how many the screen and we pass to each other.
    /// Asked again, only those since.
    public func takeLightCount() -> (pictures: Int, late: Int, quick: Int, quickTime: Double, passed: Int) {
        let watch = lightWatch
        lightWatch = LightWatch()
        return (watch.pictures, watch.late, watch.quick, watch.quickTime, LightPlayer.pictures)
    }

    /// How the light keeps up, for the log of builds made for measuring.
    public var lightReport: String {
        let (light, waits) = (lightWatch, lightWatch.waits.sorted())
        guard !waits.isEmpty else { return "SPEED light: none" }
        return "SPEED light: \(light.late) of \(light.pictures) pictures late, from the press to the screen half under "
            + String(format: "%.0f ms, 95 %% under %.0f ms", waits[waits.count / 2], waits[waits.count * 95 / 100])
            + String(format: ", drawing half under %.2f ms, 95 %% under %.2f ms", light.drawing(0.5), light.drawing(0.95))
    }

    /// Only the light, `age` seconds after a press.
    func light(pressed name: String, age: Double) -> CGImage? {
        layoutIfNeeded()
        let place = board.grid.rows.joined().map { Theme.name(of: $0.key, on: board.engine.layer) }.firstIndex(of: name)
        return place.flatMap { light.picture([Press(key: $0, time: 0, phase: 0)], at: age) }
    }

    /// The keyboard as it looks `age` seconds after these keys were pressed one after another, `apart` seconds between them.
    /// - Parameter level: what the holes show while the knob turns.
    func picture(pressed: [String] = [], apart: Double = 0, age: Double = 0, phase: Double = 0, level: Double? = nil, scale: Double = 3) -> UIImage? {
        layoutIfNeeded()
        let names = board.grid.rows.joined().map { Theme.name(of: $0.key, on: board.engine.layer) }
        let presses = pressed.enumerated().compactMap { place, name in
            names.firstIndex(of: name).map { Press(key: $0, time: Double(place) * apart, phase: phase + Double(place) * 0.618) }
        }
        let time = Double(max(pressed.count - 1, 0)) * apart + age
        if let level { knob?.turn(to: level) }
        guard let image = light.picture(presses, at: time, level: level.map { ($0, Double(knob?.frame.minX ?? bounds.width)) }) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: bounds.size, format: format).image { context in
            (theme.style.housing == nil ? theme.board : Tint(panelIsDark ? 0x1D1D1D : 0xD9DADE)).ui.setFill()
            context.fill(bounds)
            for layer in [housing, shadow, keysLayer] where !layer.isHidden {
                context.cgContext.saveGState()
                context.cgContext.translateBy(x: layer.frame.minX, y: layer.frame.minY)
                layer.render(in: context.cgContext)
                context.cgContext.restoreGState()
            }
            UIImage(cgImage: image).draw(in: light.layer.frame)
            if !bar.isHidden, level == nil { bar.layer.render(in: context.cgContext) }
            if let knob {
                context.cgContext.saveGState()
                context.cgContext.translateBy(x: knob.frame.minX, y: 0)
                knob.layer.render(in: context.cgContext)
                context.cgContext.restoreGState()
            }
            guard !choices.layer.isHidden else { return }
            context.cgContext.translateBy(x: choices.layer.frame.minX, y: choices.layer.frame.minY)
            choices.layer.render(in: context.cgContext)
        }
    }
}
