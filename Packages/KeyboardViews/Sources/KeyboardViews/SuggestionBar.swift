import KeyboardCore
import KeyboardModel
import UIKit

/// Up to three words above the keys. What was typed comes first, in quotes; the one the space bar will put in has a ground.
/// While a correction can be taken back, a small button in front of them does that. A word that is held can be removed for good: the bar asks first.
final class SuggestionBar: UIView {
    enum Choice: Equatable {
        case word(Suggestion)
        /// The last correction is taken back, to this.
        case undo(String)
        /// Never offer this word again.
        case refuse(Suggestion)
        /// The words come back.
        case cancel
    }

    /// A finger went down on a word, and lifted on it.
    var pressed: () -> Void = {}
    var pick: (Choice, _ time: Double) -> Void = { _, _ in }

    static let places = 3
    private(set) var slots: [Slot] = []
    let undo = Slot()
    static let undoWidth = 44.0
    private var lines: [CALayer] = []
    private var metrics: Metrics?
    private var shown: (suggestions: [Suggestion], undo: String?, theme: Theme, size: CGSize)?
    /// What isn't for words: the case above them, and the knob beside them.
    private var room = Room()
    struct Room: Equatable {
        var above = 0.0
        /// How much of that are waves: the words and their lower edge go down with them.
        var waves = 0.0
        var beside = 0.0
        /// In a case with holes, a piece of it that closes those behind a word.
        var cover: Cover?
    }
    struct Cover: Equatable {
        var picture: CGImage
        var size: CGSize
        /// How far it goes on beside a word.
        var beside: Double

        static func == (a: Self, b: Self) -> Bool { a.picture === b.picture && a.size == b.size && a.beside == b.beside }
    }
    private var held: (touch: UITouch, choice: Choice, time: Double)?
    /// The word it asks about.
    private(set) var asked: Suggestion?
    private var asking: Task<Void, Never>?
    private var askedAt = -Double.infinity
    /// So long the question takes no answer: the next tap may still have been meant for a word.
    static let settles = 0.5
    /// Words can be removed in this field.
    var canRefuse = true
    static let hold = Duration.milliseconds(500)
    /// A held word was long enough on its place to ask about it.
    var asks: () -> Void = {}

    init() {
        super.init(frame: .zero)
        // iOS passes no touches to a clear view of a keyboard.
        backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        for place in 0..<Self.places {
            let slot = Slot()
            slot.accessibilityIdentifier = "suggestion-\(place)"
            slot.activate = { [weak self] in self?.choose($0, .infinity) }
            slots.append(slot)
            addSubview(slot)
        }
        undo.accessibilityIdentifier = "undo"
        undo.activate = { [weak self] in self?.pick($0, .infinity) }
        addSubview(undo)
        for _ in 1..<Self.places {
            let line = CALayer()
            lines.append(line)
            layer.addSublayer(line)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// - Parameter undo: what the undo button brings back, nil without one.
    func show(_ suggestions: [Suggestion], undo original: String? = nil, theme: Theme, metrics: Metrics, room: Room = Room()) {
        let suggestions = Array(suggestions.prefix(Self.places))
        if let shown, shown == (suggestions, original, theme, bounds.size), room == self.room { return }
        // Something was typed instead of an answer.
        let wasAsked = asked != nil
        asked = nil
        self.metrics = metrics
        let isNew = wasAsked || room != self.room || shown.map { $0.theme != theme || $0.size != bounds.size || ($0.undo == nil) != (original == nil) } ?? true
        shown = (suggestions, original, theme, bounds.size)
        if isNew {
            let inset = metrics.sideInset
            let width = (bounds.width - inset - max(inset, room.beside)) / Double(Self.places)
            // It takes its room from the first word only: the others stay where they are.
            let taken = original == nil ? 0 : Self.undoWidth
            self.room = room
            func place(_ x: Double, _ width: Double) -> CGRect {
                CGRect(x: x + 3, y: room.above + 4, width: width - 6, height: bounds.height - room.above - 8)
            }
            undo.frame = place(inset, Self.undoWidth)
            undo.use(theme, size: metrics.labelSize, cover: room.cover)
            for (number, slot) in slots.enumerated() {
                slot.frame = number == 0 ? place(inset + taken, width - taken) : place(inset + width * Double(number), width)
                slot.use(theme, size: metrics.labelSize + 1, cover: room.cover)
            }
            for (place, line) in lines.enumerated() {
                line.backgroundColor = theme.letters.legend.ui.withAlphaComponent(0.16).cgColor
                line.frame = CGRect(x: inset + width * Double(place + 1) - 0.5, y: (room.above + bounds.height) / 2 - 10, width: 1, height: 20)
            }
        }
        for (place, slot) in slots.enumerated() { slot.choice = place < suggestions.count ? .word(suggestions[place]) : nil }
        for slot in slots { slot.refuses = canRefuse && slot.suggestion.map(Board.canRefuse) == true }
        undo.choice = original.map { .undo($0) }
        // Closed holes part the words already.
        for (place, line) in lines.enumerated() { line.isHidden = suggestions.count <= place + 1 || room.cover != nil }
    }

    /// Asks in the place of the words whether to remove this one, which takes the first two places.
    private func ask(about suggestion: Suggestion) {
        guard asked == nil, let shown, slots.count > 2 else { return }
        letGo()
        asked = suggestion
        askedAt = CACurrentMediaTime()
        undo.choice = nil
        slots[0].frame = slots[0].frame.union(slots[1].frame).union(undo.frame)
        for slot in slots { slot.refuses = false }
        for (slot, choice) in zip(slots, [.refuse(suggestion), nil, .cancel] as [Choice?]) {
            slot.use(shown.theme, size: slot.size, cover: room.cover)
            slot.choice = choice
        }
        for (place, line) in lines.enumerated() { line.isHidden = place == 0 || room.cover != nil }
        asks()
        UIAccessibility.post(notification: .layoutChanged, argument: slots[0])
    }

    private func choose(_ choice: Choice, _ time: Double) {
        switch choice {
        case .cancel, .refuse:
            // The words as they were, until there are new ones.
            if let shown = asked == nil ? nil : self.shown {
                asked = nil
                self.shown = nil
                show(shown.suggestions, undo: shown.undo, theme: shown.theme, metrics: metrics!, room: room)
            }
            if case .refuse = choice { pick(choice, time) }
        default: pick(choice, time)
        }
    }

    /// The holes behind the words show something else for a moment.
    var stepsAside = false {
        didSet {
            guard stepsAside != oldValue else { return }
            UIView.animate(withDuration: stepsAside ? 0.12 : 0.3, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { [self] in
                for slot in slots + [undo] { slot.alpha = stepsAside ? 0 : 1 }
            }
        }
    }

    /// How much of the bar's lower edge belongs to the letters under it: thumbs land a little high. A tool there gets less, since
    /// opening one by mistake costs more.
    static let (highEdge, lowEdge) = (8.0, 3.0)
    var edge = SuggestionBar.highEdge

    /// Only words take touches. Between and below them, and while there are none, a tap was meant for a key.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Where the words are lower, so is their end, a little: thumbs land as high as anywhere.
        let edge = max(edge - room.waves / 4, 2.5)
        return bounds.contains(point) && point.y <= bounds.height - edge && slot(near: point.x)?.choice != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A word nobody sees is not picked, and the key below it isn't pressed instead.
        guard !stepsAside, held == nil, let touch = touches.first, let slot = slot(at: touch), let choice = slot.choice else { return }
        if asked != nil, CACurrentMediaTime() - askedAt < Self.settles { return }
        held = (touch, choice, touch.timestamp)
        slot.isPressed = true
        pressed()
        guard canRefuse, slot.refuses, let suggestion = slot.suggestion else { return }
        asking = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.hold)) != nil, let self, held?.touch === touch, slot.isPressed, slot.choice == choice else { return }
            ask(about: suggestion)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let held, touches.contains(held.touch) else { return }
        for slot in slots + [undo] { slot.isPressed = slot === self.slot(at: held.touch) && slot.choice == held.choice }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let held, touches.contains(held.touch) else { return }
        let isOn = slot(at: held.touch).map { $0.choice == held.choice } ?? false
        letGo()
        if isOn { choose(held.choice, held.time) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let held, touches.contains(held.touch) { letGo() }
    }

    func letGo() {
        held = nil
        asking?.cancel()
        for slot in slots + [undo] { slot.isPressed = false }
    }

    private func slot(at touch: UITouch) -> Slot? {
        let at = touch.location(in: self)
        guard bounds.insetBy(dx: 0, dy: -12).contains(at) else { return nil }
        return slot(near: at.x)
    }

    private func slot(near x: Double) -> Slot? {
        func distance(_ slot: Slot) -> Double { max(slot.frame.minX - x, x - slot.frame.maxX, 0) }
        return (undo.choice == nil ? slots : [undo] + slots).min { distance($0) < distance($1) }
    }

    /// One word, or the undo button.
    final class Slot: UIView {
        var activate: (Choice) -> Void = { _ in }
        private let label = UILabel()
        private let arrow = UIImageView()
        private let closed = CALayer()
        private let tint = CALayer()
        private var cover: Cover?
        private var colors = KeyColors(cap: .white, legend: .black)

        var suggestion: Suggestion? { if case .word(let suggestion) = choice { suggestion } else { nil } }
        var choice: Choice? {
            didSet {
                guard choice != oldValue else { return }
                label.text = text
                if case .undo = choice { arrow.isHidden = false } else { arrow.isHidden = true }
                close(animated: true)
                ground()
            }
        }
        var isPressed = false { didSet { if isPressed != oldValue { ground() } } }
        private(set) var size = 0.0
        /// Its word can be removed.
        var refuses = false

        private var text: String? {
            switch choice {
            case .word(let suggestion): suggestion.kind == .literal ? "“\(suggestion.text)”" : suggestion.text.replacing("\n", with: " ")
            case .refuse(let suggestion): String(localized: "Never suggest “\(suggestion.text)”")
            case .cancel: String(localized: "Cancel")
            case .undo, nil: nil
            }
        }

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            tint.cornerCurve = .continuous
            for part in [closed, tint] { layer.addSublayer(part) }
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.65
            label.lineBreakMode = .byTruncatingMiddle
            addSubview(label)
            arrow.contentMode = .center
            arrow.isHidden = true
            addSubview(arrow)
            isAccessibilityElement = true
            accessibilityTraits = .button
        }

        required init?(coder: NSCoder) { fatalError() }

        func use(_ theme: Theme, size: Double, cover: Cover?) {
            (colors, self.cover, self.size) = (theme.letters, cover, size)
            label.font = .systemFont(ofSize: size)
            label.textColor = colors.legend.ui
            tint.cornerRadius = min(10, bounds.height / 2)
            closed.contents = cover?.picture
            // Only its middle gets wider.
            closed.contentsCenter = CGRect(x: 0.49, y: 0, width: 0.02, height: 1)
            label.frame = bounds.insetBy(dx: 5, dy: 0)
            arrow.image = UIImage(systemName: "arrow.uturn.backward", withConfiguration: UIImage.SymbolConfiguration(pointSize: size))
            arrow.tintColor = colors.legend.ui
            arrow.frame = bounds
            close(animated: false)
            ground()
        }

        /// The holes behind the word close as far as it reaches, and open again when it goes.
        private func close(animated: Bool) {
            let isThere = choice != nil
            guard let cover else {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                (closed.isHidden, tint.frame) = (true, bounds)
                CATransaction.commit()
                return
            }
            let width = !isThere ? 0 : arrow.isHidden ? min(label.intrinsicContentSize.width, label.bounds.width) : 18
            CATransaction.begin()
            CATransaction.setDisableActions(!animated)
            CATransaction.setAnimationDuration(0.18)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            closed.isHidden = false
            closed.opacity = isThere ? 1 : 0
            closed.bounds.size = CGSize(width: max(width + 2 * cover.beside, cover.size.width), height: cover.size.height)
            closed.position = CGPoint(x: bounds.midX, y: bounds.midY)
            CATransaction.setDisableActions(true)
            // Around the word, or it would lie on open holes.
            let ground = min(width + 20, bounds.width)
            tint.frame = CGRect(x: bounds.midX - ground / 2, y: bounds.midY - 13, width: ground, height: 26)
            CATransaction.commit()
        }

        private func ground() {
            let isButton = if case .refuse = choice { true } else { false }
            let strength = isPressed ? 0.2 : isButton || [.correction, .shortcut].contains(suggestion?.kind) ? 0.09 : 0
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tint.backgroundColor = colors.legend.ui.withAlphaComponent(strength).cgColor
            CATransaction.commit()
        }

        /// How much of the holes it closes, for tests.
        var closedWidth: Double { closed.isHidden || closed.opacity == 0 ? 0 : closed.bounds.width }

        override var accessibilityLabel: String? {
            get { if case .undo(let original) = choice { "Undo, back to \(original)" } else { suggestion?.text ?? text } }
            set {}
        }

        override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
            get {
                guard refuses, let suggestion else { return nil }
                return [UIAccessibilityCustomAction(name: String(localized: "Never suggest")) { [weak self] _ in
                    self?.activate(.refuse(suggestion))
                    return true
                }]
            }
            set {}
        }

        override func accessibilityActivate() -> Bool {
            guard let choice else { return false }
            activate(choice)
            return true
        }
    }
}
