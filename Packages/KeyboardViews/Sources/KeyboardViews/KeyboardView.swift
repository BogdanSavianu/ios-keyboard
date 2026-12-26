import KeyboardCore
import KeyboardModel
import UIKit

/// The whole keyboard in one view, which takes every touch itself: a view per key would lose the ones that land between
/// them.
public final class KeyboardView: UIView {
    public let board: Board
    public var showsGlobe = false { didSet { if showsGlobe != oldValue { setNeedsLayout() } } }
    public var pad: Pad? { didSet { if pad != oldValue { setNeedsLayout() } } }
    /// The strip above the keys, for suggestions. It is there from the start where there will be some, so the keys stay put.
    public var allowsBar = true { didSet { if allowsBar != oldValue { setNeedsLayout() } } }
    /// iOS puts its own gray behind a keyboard. In the app there is none, so we draw it.
    public var drawsBoard = false { didSet { if drawsBoard != oldValue { setNeedsLayout() } } }
    /// The app asks for a dark or light keyboard, whatever the phone is set to.
    public var hostIsDark = false { didSet { if hostIsDark != oldValue { render() } } }
    public var clicks: () -> Void = {}
    public var haptics: KeyHaptics? { didSet { if haptics !== oldValue { oldValue?.stop() } } }
    public var isActive = true
    /// A key was touched; how long until everything was handed to the system.
    public var measured: ((Double) -> Void)?
    public var openedEmoji: ((Double) -> Void)?

    private let shadow = CALayer()
    private let keysLayer = CALayer()
    private let light = LightPlayer()
    private let choices = ChoicesView()
    let bar = SuggestionBar()
    private var keys: [(layer: CALayer, print: CALayer, small: CALayer, cap: Cap?)] = []
    private let flash = CALayer()
    private var caps = Caps()
    private var theme = Theme.standard(dark: true, accents: false)
    /// The letters and the numbers lie differently: both shadows are kept.
    private var shadows: [(frames: [CGRect], plate: CGRect, isDark: Bool, picture: CGImage?)] = []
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
        flash.zPosition = 1
        for sublayer in [shadow, keysLayer, light.layer, choices.layer] { layer.addSublayer(sublayer) }
        addSubview(bar)
        // The letters a held key offers may reach over the bar.
        choices.layer.zPosition = 2
        bar.pressed = { [weak self] in
            self?.clicks()
            self?.haptics?.press(.character(""))
        }
        bar.pick = { [weak self] in self?.pick($0, at: $1) }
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
        board.fingers.roomAbove = barHeight
        board.layOut(
            Place(
                width: bounds.width, isShort: traitCollection.verticalSizeClass == .compact, showsGlobe: showsGlobe, pad: pad))
        render()
    }

    var barHeight: Double {
        board.searchesEmoji || board.panel != nil || allowsBar && pad == nil && board.showsSuggestions ? board.metrics.barHeight : 0
    }

    private var isDark: Bool {
        switch board.settings.appearance {
        case .automatic: panelIsDark
        case .light: false
        case .dark: true
        }
    }

    /// iOS's gray follows the phone and the app, not our settings.
    private var panelIsDark: Bool { hostIsDark || traitCollection.userInterfaceStyle == .dark }

    // MARK: Drawing

    private func render() {
        guard isActive, let shown = board.shown, bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let (grid, metrics) = (board.grid, board.metrics)
        let wanted = barHeight + metrics.keysHeight
        if height.constant != wanted { height.constant = wanted }
        theme = Theme.standard(dark: isDark, accents: board.settings.accentKeys, material: board.settings.material)
        caps.scale = max(traitCollection.displayScale, 1)
        // The keys lie on what iOS draws behind a keyboard, so no edge of ours shows. A clear view would get no touches.
        backgroundColor = drawsBoard ? theme.board.ui : UIColor(white: theme.isDark ? 0 : 1, alpha: 0.004)
        cornerConfiguration = .corners(radius: .fixed(drawsBoard ? metrics.cornerRadius + 6 : 0))
        keysLayer.frame = CGRect(x: 0, y: barHeight, width: bounds.width, height: metrics.keysHeight)
        let items = grid.rows.flatMap { $0 }
        while keys.count < items.count {
            let (layer, print, small) = (CALayer(), CALayer(), CALayer())
            layer.addSublayer(print)
            layer.addSublayer(small)
            keysLayer.addSublayer(layer)
            keys.append((layer, print, small, nil))
        }
        var prints: [Print] = []
        for (place, key) in keys.enumerated() {
            key.layer.isHidden = place >= items.count
            guard place < items.count else { continue }
            let item = items[place]
            let cap = cap(for: board.face(of: item.key), key: item.key, frame: item.frame, on: board.engine.layer)
            prints.append(cap.print)
            let frame = CGRect(item.frame)
            if key.layer.bounds.size != frame.size || key.layer.position != CGPoint(x: frame.midX, y: frame.midY) {
                key.layer.bounds.size = frame.size
                key.layer.position = CGPoint(x: frame.midX, y: frame.midY)
            }
            if key.cap != cap {
                key.layer.contents = caps.blank(of: cap)
                let print = caps.print(of: cap)
                key.print.contents = print?.picture
                key.print.frame = print?.frame ?? .zero
                let small = caps.small(of: cap)
                key.small.contents = small?.picture
                key.small.frame = small?.frame ?? .zero
                keys[place].cap = cap
            }
        }
        let plate = plate(under: items.map { CGRect($0.frame) })
        shadow.frame = keysLayer.frame
        shadow.contents = shadowPicture(under: items.map { CGRect($0.frame) }, on: plate)
        light.shrinks = !UIAccessibility.isReduceMotionEnabled
        light.use(
            grid, shown, prints: prints, plate: plate, theme: theme, material: board.settings.material, metrics: metrics,
            settings: board.settings.light.played(
                reduceMotion: UIAccessibility.isReduceMotionEnabled, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled),
            size: CGSize(width: bounds.width, height: barHeight + metrics.keysHeight), top: barHeight, scale: caps.scale)
        layGlobe(over: items)
        showBar()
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

    // MARK: Suggestions

    /// Words above the keys lie on what iOS draws, not on our keys: a dark keyboard in a light app needs dark ones.
    private var reads: Theme { drawsBoard || theme.isDark == panelIsDark ? theme : Theme.standard(dark: panelIsDark, accents: false) }

    private func showBar() {
        showSearch()
        showPanel()
        bar.isHidden = barHeight == 0 || board.showsEmoji || board.searchesEmoji || board.panel != nil
        guard !bar.isHidden else { return }
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: barHeight)
        bar.edge = barEdge
        bar.show(board.suggestions, undo: board.undoable, theme: reads, metrics: board.metrics)
    }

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
        list.frame = clipboardFrame.offsetBy(dx: 0, dy: barHeight).insetBy(dx: 0, dy: -ClipboardPanel.apart)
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
    private func plate(under frames: [CGRect]) -> CGRect {
        let room = board.panel == .clipboard ? [clipboardFrame] : []
        return Caps.plate(under: frames + room, in: keysLayer.bounds.size) ?? .zero
    }

    /// From under the tools to the end of the last row, seen from the first of the keys.
    private var clipboardFrame: CGRect {
        let metrics = board.metrics
        let above = metrics.topInset + (board.showsTools ? metrics.shortHeight + metrics.rowGap : 0)
        return CGRect(
            x: metrics.sideInset, y: above, width: bounds.width - 2 * metrics.sideInset,
            height: metrics.keysHeight - above - metrics.bottomInset)
    }

    private func shadowPicture(under frames: [CGRect], on plate: CGRect) -> CGImage? {
        if let made = shadows.first(where: { $0.frames == frames && $0.plate == plate && $0.isDark == theme.isDark }) { return made.picture }
        let picture = Caps.shadow(of: frames, on: plate, size: shadow.bounds.size, metrics: board.metrics, isDark: theme.isDark)
        shadows = shadows.suffix(2) + [(frames, plate, theme.isDark, picture)]
        return picture
    }

    private func cap(for face: KeyFace, key: Key, frame: Rect, on layer: KeyboardLayer) -> Cap {
        let (material, metrics) = (board.settings.material, board.metrics)
        let (shape, opacity) = (Look.shape(material, metrics), Look.opacity(material))
        let share = metrics.share(frame.height)
        return Cap(
            size: CGSize(width: frame.width, height: frame.height),
            print: Print(
                face, letterSize: metrics.letterSize * share, labelSize: metrics.labelSize * (1 + share) / 2,
                top: CGSize(width: frame.width - 2 * shape.side, height: frame.height - shape.top - shape.bottom)),
            isDimmed: face.isDimmed, colors: colors(of: key, on: layer), opacity: opacity,
            ground: opacity < 1 && !drawsBoard && theme.isDark != panelIsDark ? theme.board : nil, shape: shape,
            isDark: theme.isDark, radius: metrics.cornerRadius(of: frame.height))
    }

    /// The tool whose panel is open, and the equals sign, stand out.
    private func colors(of key: Key, on layer: KeyboardLayer) -> KeyColors {
        guard board.openTool.map({ KeyTool(key) == $0 }) ?? false || board.panel != nil && key.action == .character("=") else {
            return theme.colors(of: key, on: layer)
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
        let start = CACurrentMediaTime()
        var wanted = keys.filter { !$0.layer.isHidden }.compactMap(\.cap)
        for layer in [KeyboardLayer.letters, .numbers] {
            for item in board.keys(on: layer) {
                var face = board.face(of: item.key, on: layer)
                wanted.append(cap(for: face, key: item.key, frame: item.frame, on: layer))
                guard layer == .letters, case .character(let value) = item.key.action, value.count == 1 else { continue }
                for text in [value, value.uppercased()] {
                    face.content = .letter(text)
                    wanted.append(cap(for: face, key: item.key, frame: item.frame, on: layer))
                }
            }
        }
        for layer in [KeyboardLayer.letters, .numbers] {
            let frames = board.keys(on: layer).map { CGRect($0.frame) }
            if board.panel == nil, !frames.isEmpty { _ = shadowPicture(under: frames, on: plate(under: frames)) }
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
                    open, theme: theme, metrics: board.metrics, top: barHeight, scale: traitCollection.displayScale)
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

    /// The key goes down at once, and without light it brightens instead.
    private func sink(_ place: Int) {
        let layer = keys[place].layer
        withoutActions {
            if light.shrinks, layer.bounds.width > 0 {
                let (width, height) = (layer.bounds.width, layer.bounds.height)
                layer.transform = CATransform3DMakeScale(1 - 2 * LightPlayer.sinking / width, 1 - 2 * LightPlayer.sinking / height, 1)
            }
            guard board.settings.light.press == .off || board.settings.light.strength <= 0 else { return }
            flash.frame = layer.frame
            flash.cornerRadius = board.metrics.cornerRadius(of: layer.bounds.height)
            flash.backgroundColor = (theme.isDark ? UIColor.white : .black).cgColor
        }
        guard board.settings.light.press == .off || board.settings.light.strength <= 0 else { return }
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
        guard isActive, !board.showsEmoji else { return }
        let start = CACurrentMediaTime()
        for touch in new.sorted(by: { $0.timestamp < $1.timestamp }) {
            let at = touch.location(in: self)
            // The bar above the keys is not theirs, apart from its lowest part: thumbs land a little high.
            guard at.y > barHeight - barEdge else { continue }
            lastTouch += 1
            touches[touch] = (lastTouch, nil)
            board.fingers.land(lastTouch, x: at.x, y: at.y - barHeight, at: touch.timestamp)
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
            board.fingers.move(known.id, x: at.x, y: at.y - barHeight, at: touch.timestamp)
            lastTouch = last
        }
        schedule()
    }

    override public func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
        let start = CACurrentMediaTime()
        for touch in ended.sorted(by: { $0.timestamp < $1.timestamp }) {
            guard let known = touches.removeValue(forKey: touch) else { continue }
            let at = touch.location(in: self)
            board.fingers.lift(known.id, x: at.x, y: at.y - barHeight, at: touch.timestamp)
            if let key = known.key {
                rise(key)
                haptics?.release()
            }
        }
        schedule()
        measured?(CACurrentMediaTime() - start)
    }

    override public func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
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
        var area = CGRect(frame).insetBy(dx: -board.metrics.keyGap / 2, dy: -board.metrics.rowGap / 2).offsetBy(dx: 0, dy: barHeight)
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
        panel.use(theme, metrics: board.metrics)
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
            if elements?.shown != shown || elements?.top != barHeight {
                let keys = board.grid.rows.joined().enumerated().filter { $1.key.action != .nextKeyboard }.map { place, item in
                    KeyElement(
                        item.key, place: place, frame: CGRect(item.frame).offsetBy(dx: 0, dy: barHeight), on: board.engine.layer, in: self)
                }
                elements = (shown, barHeight, keys)
            }
            let words: [Any] = bar.isHidden ? [] : ([bar.undo] + bar.slots).filter { $0.choice != nil }
            return words + [searchBar, panelBar].compactMap(\.self) + (elements?.keys ?? []) + [clipboard].compactMap(\.self) + [globeButton].compactMap { $0?.isHidden == false ? $0 : nil }
        }
        set {}
    }

    /// Types a key without a finger on it. False when another key took its place meanwhile.
    func press(_ element: KeyElement) -> Bool {
        let place = element.place
        guard isActive, let (key, frame) = Array(board.grid.rows.joined()).dropFirst(place).first, key == element.key else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        lastTouch += 1
        board.fingers.land(lastTouch, x: frame.midX, y: frame.midY, at: now)
        board.fingers.lift(lastTouch, x: frame.midX, y: frame.midY, at: now)
        rise(place)
        schedule()
        return true
    }

    // MARK: Coming and going

    /// The keyboard goes away: nothing may move or run until it is back.
    public func leave() {
        board.leave()
        toRead = nil
        timer?.invalidate()
        timer = nil
        touches = [:]
        light.stop()
        bar.letGo()
        haptics?.stop()
        withoutActions {
            choices.layer.isHidden = true
            for key in keys {
                key.layer.transform = CATransform3DIdentity
                key.layer.opacity = 1
            }
            light.layer.opacity = 1
        }
        isActive = false
    }

    public func come() {
        isActive = true
        setNeedsLayout()
        light.keepMoving()
    }

    /// Memory is short: whatever can be drawn again goes.
    public func trimMemory() {
        caps.keep(Set(keys.filter { !$0.layer.isHidden }.compactMap(\.cap)))
        shadows = []
    }

    var lightIsPlaying: Bool { light.isPlaying }
    var lightHasCanvas: Bool { light.hasCanvas }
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

    /// The keyboard as it looks `age` seconds after these keys were pressed one after another, `apart` seconds between them.
    func picture(pressed: [String] = [], apart: Double = 0, age: Double = 0, phase: Double = 0, scale: Double = 3) -> UIImage? {
        layoutIfNeeded()
        let names = board.grid.rows.joined().map { Theme.name(of: $0.key, on: board.engine.layer) }
        let presses = pressed.enumerated().compactMap { place, name in
            names.firstIndex(of: name).map { Press(key: $0, time: Double(place) * apart, phase: phase + Double(place) * 0.618) }
        }
        let time = Double(max(pressed.count - 1, 0)) * apart + age
        guard let image = light.picture(presses, at: time) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: bounds.size, format: format).image { context in
            theme.board.ui.setFill()
            context.fill(bounds)
            for layer in [shadow, keysLayer] {
                context.cgContext.saveGState()
                context.cgContext.translateBy(x: layer.frame.minX, y: layer.frame.minY)
                layer.render(in: context.cgContext)
                context.cgContext.restoreGState()
            }
            UIImage(cgImage: image).draw(in: light.layer.frame)
            guard !choices.layer.isHidden else { return }
            context.cgContext.translateBy(x: choices.layer.frame.minX, y: choices.layer.frame.minY)
            choices.layer.render(in: context.cgContext)
        }
    }
}
